import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mawidi/core/errors.dart';
import 'package:mawidi/data/ai/demo_analyzer.dart';
import 'package:mawidi/data/ai/symptom_ai.dart';
import 'package:mawidi/data/location/location_service.dart';
import 'package:mawidi/data/models/models.dart';
import 'package:mawidi/data/models/views.dart';
import 'package:mawidi/data/source/local_fake_data_source.dart';
import 'package:mawidi/features/doctors/recommendation.dart';

import 'helpers.dart';

StaffSummary doc(String id, String specialty, {double? lat, double? lng, bool active = true}) => StaffSummary(
  id: id,
  name: id,
  title: '',
  serviceIds: const [],
  specialty: specialty,
  isActive: active,
  clinic: lat == null ? null : ClinicLocation(name: id, address: '', lat: lat, lng: lng!),
);

void main() {
  group('مواعيد كل طبيب', () {
    test('getStaffAvailability: يعيد 31 يوماً ويستثني الإجازة والمحجوز', () async {
      final h = Harness();
      await h.book('C-A', start: at(dayD, '09:00'));
      final days = await h.ds.getStaffAvailability('S-A');
      expect(days.length, 31);
      final d = days.firstWhere((x) => x.date == dayD);
      final times = d.slots.map((s) => ct.localMinuteOf(s.startsAt)).toList();
      expect(times, isNot(contains(540))); // 09:00 محجوز
      expect(times, isNot(contains(660))); // 11:00 إجازة
      expect(times, contains(570));
    });

    test('طبيب غير نشط: مرفوض', () async {
      final h = Harness();
      await expectLater(() => h.ds.getStaffAvailability('S-D'), throwsCode(ErrorCode.staffUnavailable));
    });
  });

  group('ترقية البيانات المحفوظة', () {
    test('v1 → v2 تضيف الاختصاص والعيادة دون فقد الحجوزات', () async {
      final h = Harness();
      await h.book('C-A', start: at(dayD, '09:00'));
      final json = (jsonDecode(h.store.data[LocalFakeDataSource.dbKey]!) as Map).cast<String, Object?>();
      json['schema_version'] = 1;
      for (final s in json['staff'] as List) {
        (s as Map)
          ..remove('specialty')
          ..remove('clinic');
        s['id'] = s['id'] == 'S-A' ? 'st-a' : s['id']; // طبيب معروف في seed
      }
      for (final b in json['bookings'] as List) {
        if ((b as Map)['staff_id'] == 'S-A') b['staff_id'] = 'st-a';
      }
      h.store.data[LocalFakeDataSource.dbKey] = jsonEncode(json);
      final ds = h.restart();
      await ds.selectDemoAccount('acc-C-A');
      expect((await ds.listMyBookings()).length, 1);
      final staff = await ds.listStaff();
      final a = staff.firstWhere((s) => s.id == 'st-a');
      expect(a.specialty, 'general');
      expect(a.clinic, isNotNull);
      final saved = jsonDecode(h.store.data[LocalFakeDataSource.dbKey]!) as Map;
      expect(saved['schema_version'], 3);
    });

    test('المدير يحدّث العيادة والاختصاص', () async {
      final h = Harness();
      await h.as('AD-1');
      const c = ClinicLocation(name: 'ع', address: 'دمشق', lat: 33.5, lng: 36.3);
      final s = await h.ds.adminUpdateStaff(
        'S-A',
        fullName: 'أحمد',
        title: 'قلبية',
        specialty: 'cardiology',
        clinic: c,
      );
      expect(s.specialty, 'cardiology');
      expect(s.clinic!.lat, 33.5);
      await expectLater(
        () => h.ds.adminUpdateStaff(
          'S-A',
          fullName: 'أحمد',
          title: '',
          clinic: const ClinicLocation(name: 'x', address: 'y', lat: 120, lng: 0),
        ),
        throwsCode(ErrorCode.validation),
      );
    });
  });

  group('المسافة والترشيح', () {
    test('Haversine: المزة ← باب توما ≈ 6 كم', () {
      final km = distanceKm(33.5030, 36.2520, 33.5130, 36.3170);
      expect(km, inInclusiveRange(5.5, 6.6));
      expect(distanceText(0.4), '400 م');
      expect(distanceText(3.24), '3.2 كم');
    });

    test('الاختصاص الأنسب أولاً، ثم من لديه مواعيد، ثم الأقرب', () {
      final now = DateTime.utc(2026, 12, 1);
      final doctors = [
        doc('gp-far', 'general', lat: 33.40, lng: 36.20),
        doc('gp-near', 'general', lat: 33.50, lng: 36.25),
        doc('gp-nearest-nosl', 'general', lat: 33.503, lng: 36.252),
        doc('ent', 'ent', lat: 33.60, lng: 36.40),
        doc('derm', 'dermatology', lat: 33.50, lng: 36.25),
        doc('ent-off', 'ent', active: false),
      ];
      double? dist(StaffSummary s) =>
          s.clinic == null ? null : distanceKm(33.503, 36.252, s.clinic!.lat, s.clinic!.lng);
      final r = rankDoctors(
        doctors: doctors,
        picks: const [SpecialtyPick('ent', 'أذن'), SpecialtyPick('general', 'بديل')],
        distance: dist,
        nextSlots: {'gp-far': now, 'gp-near': now, 'gp-nearest-nosl': null, 'ent': now},
      );
      expect(r.map((x) => x.staff.id), ['ent', 'gp-near', 'gp-far', 'gp-nearest-nosl']);
      expect(r.first.reason, 'أذن');
    });
  });

  group('عميل تحليل الأعراض', () {
    const okBody = {
      'is_medical': true,
      'urgency': 'urgent',
      'urgency_reason': 'حرارة مرتفعة',
      'summary': 'التهاب حلق محتمل',
      'possible_conditions': [
        {'name': 'التهاب بلعوم', 'likelihood': 'high', 'explanation': '...'},
      ],
      'red_flags': ['صعوبة تنفس'],
      'recommended_specialties': [
        {'id': 'ent', 'reason': 'الحلق'},
      ],
      'self_care': ['سوائل'],
      'questions_for_doctor': ['هل أحتاج مضاداً حيوياً؟'],
    };

    test('يرسل الاختصاصات دون بيانات شخصية ويحلل الرد', () async {
      late Map<String, Object?> sent;
      final client = SymptomAiClient(
        httpClient: MockClient((req) async {
          expect(req.url.path, '/analyze');
          sent = (jsonDecode(req.body) as Map).cast<String, Object?>();
          return http.Response.bytes(
            utf8.encode(jsonEncode(okBody)),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      await client.setServerUrl('http://test:8787/');
      final a = await client.analyze(
        const SymptomRequest(symptoms: 'ألم حلق وحرارة', age: 30, sex: 'male'),
        availableSpecialties: {'general', 'ent'},
      );
      expect(a.urgency, Urgency.urgent);
      expect(a.conditions.single.likelihoodLabel, 'احتمال مرتفع');
      expect(a.specialties.single.id, 'ent');
      expect(sent.keys.toSet(), {'symptoms', 'age', 'sex', 'duration', 'specialties'});
      final specs = (sent['specialties'] as List).cast<Map>();
      expect(specs.firstWhere((s) => s['id'] == 'ent')['available'], isTrue);
      expect(specs.firstWhere((s) => s['id'] == 'cardiology')['available'], isFalse);
    });

    test('أخطاء الخادم تتحول لرسائل عربية مفهومة', () async {
      Future<String> failWith(int code, String err) async {
        final client = SymptomAiClient(
          httpClient: MockClient((_) async => http.Response(jsonEncode({'error': err}), code)),
        );
        await client.setServerUrl('http://test');
        try {
          await client.analyze(const SymptomRequest(symptoms: 'صداع'), availableSpecialties: {});
          return 'no error';
        } on AiFailure catch (e) {
          return e.message;
        }
      }

      expect(await failWith(429, 'rate_limited'), contains('دقيقة'));
      expect(await failWith(503, 'ai_not_configured'), contains('غير مُعدّ'));
      expect(await failWith(422, 'refusal'), contains('طبيب عام'));
    });

    test('تعذر الاتصال', () async {
      final client = SymptomAiClient(httpClient: MockClient((_) async => throw http.ClientException('down')));
      await client.setServerUrl('http://test');
      expect(
        () => client.analyze(const SymptomRequest(symptoms: 'صداع'), availableSpecialties: {}),
        throwsA(isA<AiFailure>().having((e) => e.message, 'msg', contains('تعذر الاتصال'))),
      );
    });
  });

  group('الوضع التجريبي', () {
    const all = {'general', 'dental', 'pediatrics', 'ent', 'ophthalmology', 'cardiology', 'dermatology', 'orthopedics'};
    SymptomAnalysis run(String t, {int? age}) => DemoSymptomAnalyzer.analyze(
      SymptomRequest(symptoms: t, age: age),
      availableSpecialties: all,
    );

    test('ألم أسنان ← طب الأسنان', () {
      final a = run('عندي ألم بضرسي من يومين');
      expect(a.isDemo, isTrue);
      expect(a.specialties.first.id, 'dental');
    });

    test('ألم صدر مع ضيق نفس ← إسعاف', () {
      expect(run('ألم في الصدر وضيق نفس وتعرق').urgency, Urgency.emergency);
    });

    test('طفل مع حرارة ← أطفال أولاً', () {
      final a = run('حرارة وسعال', age: 5);
      expect(a.specialties.first.id, 'pediatrics');
      expect(a.specialties.map((s) => s.id), contains('general'));
    });

    test('لا تطابقات خاطئة: «انتظر» و«أشعر» لا تعني عيون أو جلدية', () {
      final a = run('أشعر بتعب عام وانتظر النتيجة');
      expect(a.specialties.map((s) => s.id), isNot(contains('ophthalmology')));
      expect(a.specialties.map((s) => s.id), isNot(contains('dermatology')));
      expect(a.specialties.map((s) => s.id), contains('general'));
    });

    test('الاختصاص غير المتوفر ← طبيب عام كبديل', () {
      final a = DemoSymptomAnalyzer.analyze(
        const SymptomRequest(symptoms: 'وجع بأذني'),
        availableSpecialties: {'general'},
      );
      expect(a.specialties.map((s) => s.id), ['ent', 'general']);
    });
  });
}
