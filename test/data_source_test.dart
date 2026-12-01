import 'package:flutter_test/flutter_test.dart';
import 'package:mawidi/core/center_time.dart';
import 'package:mawidi/core/errors.dart';
import 'package:mawidi/data/models/models.dart';
import 'package:mawidi/data/models/views.dart';
import 'package:mawidi/data/repositories.dart';

import 'helpers.dart';

void main() {
  late Harness h;
  setUp(() => h = Harness());

  group('الحسابات والجلسة', () {
    test('AC-AUTH-01 اختيار حساب جاهز يعيد الدور من البيانات', () async {
      final s = await h.ds.selectDemoAccount('acc-C-A');
      expect(s.role, Role.customer);
      expect((await h.ds.selectDemoAccount('acc-AD-1')).role, Role.admin);
    });

    test('AC-AUTH-02 / AC-DEMO-02 استعادة الجلسة بعد إعادة التشغيل والخروج', () async {
      await h.as('U-SA');
      final ds2 = h.restart();
      expect((await ds2.currentSession())!.staffId, 'S-A');
      await ds2.signOut();
      expect(await h.restart().currentSession(), isNull);
    });

    test('AC-AUTH-03 / AC-SEC-03 تعديل الاسم فقط دون الدور', () async {
      await h.as('C-A');
      final p = await h.ds.updateMyName('  اسم جديد ');
      expect(p.fullName, 'اسم جديد');
      expect(p.role, Role.customer);
      await expectLater(() => h.ds.updateMyName('  '), throwsCode(ErrorCode.validation));
    });

    test('AC-DEMO-03 إعادة الضبط تعيد seed وتمسح الجلسة', () async {
      await h.book('C-A', start: at(dayD, '09:00'));
      await h.ds.resetDemoData();
      expect(await h.ds.currentSession(), isNull);
      await h.as('C-A');
      expect(await h.ds.listMyBookings(), isEmpty);
    });

    test('بيانات تالفة لا تُستبدل بصمت', () async {
      h.store.data['mawidi.db.v1'] = '{bad json';
      h.restart();
      await expectLater(() => h.ds.listServices(), throwsCode(ErrorCode.corruptData));
      await h.ds.resetDemoData();
      expect(await h.ds.listServices(), isNotEmpty);
    });
  });

  group('الكتالوج', () {
    test('AC-SRV-01 النشط للزائر والكل للمدير', () async {
      expect((await h.ds.listServices()).map((s) => s.id), ['SV-A', 'SV-B']);
      await h.as('AD-1');
      expect((await h.ds.listServices()).length, 3);
    });

    test('AC-SRV-02 الموظفون النشطون المرتبطون فقط', () async {
      expect((await h.ds.listEligibleStaff('SV-A')).map((s) => s.id).toSet(), {'S-A', 'S-B'});
      expect(await h.ds.listEligibleStaff('SV-OFF'), isEmpty);
    });

    test('AC-STAFF-01 الربط فريد', () async {
      await h.as('AD-1');
      await h.ds.adminSetStaffService('S-A', 'SV-A', true);
      await h.ds.adminSetStaffService('S-A', 'SV-A', true);
      final st = (await h.ds.listStaff()).firstWhere((s) => s.id == 'S-A');
      expect(st.serviceIds.where((x) => x == 'SV-A').length, 1);
    });
  });

  group('الخانات', () {
    Future<List<String>> slots(LocalDate d, {String staff = 'S-A'}) async => (await h.ds.getAvailableSlots(
      serviceId: 'SV-A',
      staffId: staff,
      date: d,
    )).map((s) => formatMinute(ct.localMinuteOf(s.startsAt))).toList();

    test('AC-SLOT-01 / AC-SLOT-04 / AC-TIME-02 الغياب يحجب الخانات المتداخلة', () async {
      expect(await slots(dayD), ['09:00', '09:30', '10:00', '10:30', '12:00', '12:30']);
    });

    test('AC-SLOT-06 / AC-STAFF-02 شبكة من بداية الفترة وفترتان منفصلتان', () async {
      await h.as('AD-1');
      final d = const LocalDate(2026, 12, 5);
      final wh = (await h.ds.adminStaffSchedule('S-B')).hours.firstWhere((x) => x.weekday == d.weekday);
      await h.ds.adminUpdateWorkingHours(wh.id, 555, 615); // 09:15–10:15
      await h.ds.adminAddWorkingHours('S-B', d.weekday, 900, 960); // 15:00–16:00
      expect(await slots(d, staff: 'S-B'), ['09:15', '09:45', '15:00', '15:30']);
      await h.as('C-A');
      expect(
        () => h.ds.createBooking(serviceId: 'SV-A', staffId: 'S-B', startsAt: at(d, '09:30')),
        throwsCode(ErrorCode.invalidSlot),
      );
    });

    test('AC-SLOT-02 / AC-SLOT-03 / AC-TIME-03 رفض خارج الشبكة أو الدوام', () async {
      await h.as('C-A');
      for (final t in ['09:10', '12:45', '13:00', '08:30']) {
        await expectLater(
          () => h.ds.createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, t)),
          throwsCode(ErrorCode.invalidSlot),
          reason: t,
        );
      }
    });

    test('AC-SLOT-04 رفض الحجز داخل الإجازة', () async {
      await h.as('C-A');
      await expectLater(
        () => h.ds.createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, '11:30')),
        throwsCode(ErrorCode.staffUnavailable),
      );
    });

    test('AC-SLOT-05 رفض الماضي والوقت الحالي', () async {
      h.clock.current = at(dayD, '10:00');
      await h.as('C-A');
      for (final t in ['09:30', '10:00']) {
        await expectLater(
          () => h.ds.createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, t)),
          throwsCode(ErrorCode.invalidSlot),
        );
      }
      expect(await slots(dayD), ['10:30', '12:00', '12:30']);
    });

    test('AC-SLOT-07 قبول اليوم الثلاثين ورفض الحادي والثلاثين', () async {
      final today = ct.today(baseNow);
      expect(await slots(today.addDays(31)), isEmpty);
      await h.as('C-A');
      final ok = await h.ds.createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(today.addDays(30), '12:30'));
      expect(ok.status, BookingStatus.confirmed);
      await expectLater(
        () => h.ds.createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(today.addDays(31), '09:00')),
        throwsCode(ErrorCode.invalidSlot),
      );
    });

    test('AC-TIME-06 اللحظات UTC وعرض توقيت دمشق', () {
      final u = at(dayD, '09:00');
      expect(u.isUtc, isTrue);
      expect(u.hour, 6); // دمشق UTC+3 وفق قاعدة IANA الحالية
      expect(ct.localMinuteOf(u), 540);
    });

    test('AC-TIME-07 حواف الانتقال الزمني (2021 كان فيه توقيت صيفي)', () {
      // 2021-03-26 00:00 في دمشق وقت غير موجود (قفزة من 00:00 إلى 01:00)
      final gap = ct.localToUtc(const LocalDate(2021, 3, 26), 0);
      expect(gap, isNull);
      final s = ct.startOfDayUtc(const LocalDate(2021, 3, 26));
      expect(ct.localMinuteOf(s), 60);
    });
  });

  group('الحجز', () {
    test('AC-BOOK-01 / AC-SEC-04/05 المالك والنهاية والسعر من المصدر', () async {
      final b = await h.book('C-A', start: at(dayD, '09:00'));
      expect(b.customerId, 'C-A');
      expect(b.endsAt.difference(b.startsAt), const Duration(minutes: 30));
      expect(b.priceAtBooking, 1000000);
      expect(b.currencyAtBooking, 'SYP');
      expect(b.status, BookingStatus.confirmed);
    });

    test('AC-BOOK-02 / AC-SEC-14 رفض موظف لا يقدم الخدمة', () async {
      await expectLater(
        () => h.book('C-A', service: 'SV-B', start: at(dayD, '09:00')),
        throwsCode(ErrorCode.staffUnavailable),
      );
    });

    test('AC-BOOK-03 رفض الخدمة أو الموظف المعطل', () async {
      await expectLater(
        () => h.book('C-A', service: 'SV-OFF', start: at(dayD, '09:00')),
        throwsCode(ErrorCode.serviceUnavailable),
      );
      await expectLater(
        () => h.book('C-A', staff: 'S-D', start: at(dayD, '09:00')),
        throwsCode(ErrorCode.staffUnavailable),
      );
    });

    test('AC-BOOK-04 / AC-CON-01 طلبان متزامنان: نجاح واحد فقط', () async {
      await h.as('C-A');
      h.faults.writeDelay = const Duration(milliseconds: 20);
      final results = await Future.wait([
        h.ds
            .createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, '09:00'))
            .then((_) => 'ok', onError: (e) => '$e'),
        h.ds
            .createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, '09:00'))
            .then((_) => 'ok', onError: (e) => '$e'),
      ]);
      expect(results.where((r) => r == 'ok').length, 1);
      expect((await h.ds.listMyBookings()).length, 1);
    });

    test('AC-CON-02 موظفان مختلفان في الوقت نفسه', () async {
      await h.book('C-A', start: at(dayD, '09:00'));
      await h.book('C-B', staff: 'S-B', start: at(dayD, '09:00'));
    });

    test('AC-BOOK-05 / AC-TIME-01 حجزان متجاوران مسموحان', () async {
      await h.book('C-A', start: at(dayD, '09:00'));
      await h.book('C-B', start: at(dayD, '09:30'));
    });

    test('AC-BOOK-06 / AC-DEMO-05 تعديل السعر لا يغير السعر التاريخي', () async {
      final b = await h.book('C-A', start: at(dayD, '09:00'));
      await h.as('AD-1');
      await h.ds.adminUpdateService('SV-A', name: 'أ', priceMinor: 9900);
      final all = await h.ds.listAllBookings();
      expect(all.single.booking.priceAtBooking, b.priceAtBooking);
    });

    test('AC-BOOK-07 / AC-SEC-02 الزبون يرى حجوزاته فقط', () async {
      await h.book('C-A', start: at(dayD, '09:00'));
      await h.book('C-B', start: at(dayD, '09:30'));
      await h.as('C-A');
      final mine = await h.ds.listMyBookings();
      expect(mine.map((v) => v.booking.customerId).toSet(), {'C-A'});
    });

    test('AC-SEC-01 / AC-TIME-05 حجز بلا جلسة مرفوض', () async {
      await expectLater(
        () => h.ds.createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, '09:00')),
        throwsCode(ErrorCode.authRequired),
      );
    });

    test('FR-22 الموظف والمدير لا يحجزان', () async {
      for (final u in ['U-SA', 'AD-1']) {
        await h.as(u);
        await expectLater(
          () => h.ds.createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, '09:00')),
          throwsCode(ErrorCode.forbidden),
        );
      }
    });
  });

  group('الإلغاء', () {
    late Booking b;
    setUp(() async => b = await h.book('C-A', start: at(dayD, '12:00')));

    test('AC-CAN-01 قبل 3 ساعات يحرر الخانة ويسجل المنفذ', () async {
      h.clock.current = at(dayD, '09:00');
      final c = await h.ds.cancelBooking(b.id);
      expect(c.status, BookingStatus.cancelled);
      expect(c.cancelledBy, 'C-A');
      expect(c.cancelledAt, h.clock.now());
      await h.book('C-B', start: at(dayD, '12:00')); // AC-CON-04
    });

    test('AC-CAN-02 ساعتان بالضبط مسموح', () async {
      h.clock.current = at(dayD, '10:00');
      expect((await h.ds.cancelBooking(b.id)).status, BookingStatus.cancelled);
    });

    test('AC-CAN-03 ساعة و59 دقيقة مرفوض دون تغيير', () async {
      h.clock.current = at(dayD, '10:01');
      await expectLater(() => h.ds.cancelBooking(b.id), throwsCode(ErrorCode.cancelWindowPassed));
      expect((await h.ds.listMyBookings()).single.status, BookingStatus.confirmed);
    });

    test('AC-CAN-04 رفض إلغاء حجز زبون آخر', () async {
      await h.as('C-B');
      await expectLater(() => h.ds.cancelBooking(b.id), throwsCode(ErrorCode.forbidden));
    });

    test('AC-CAN-05 رفض إلغاء الحالة النهائية', () async {
      await h.ds.cancelBooking(b.id);
      await expectLater(() => h.ds.cancelBooking(b.id), throwsCode(ErrorCode.invalidState));
    });

    test('AC-ADM-03 إلغاء المدير بسبب إلزامي قبل البداية فقط', () async {
      await h.as('AD-1');
      h.clock.current = at(dayD, '11:59');
      await expectLater(() => h.ds.cancelBooking(b.id, reason: ' '), throwsCode(ErrorCode.validation));
      final c = await h.ds.cancelBooking(b.id, reason: 'طارئ');
      expect(c.cancellationReason, 'طارئ');
      expect(c.cancelledBy, 'AD-1');
      final b2 = await h.book('C-B', start: at(dayD, '12:30'));
      await h.as('AD-1');
      h.clock.current = at(dayD, '12:30');
      await expectLater(() => h.ds.cancelBooking(b2.id, reason: 'x'), throwsCode(ErrorCode.invalidState));
    });
  });

  group('الموظف والإكمال', () {
    test('AC-STF-01 / AC-SEC-08/10 الموظف يرى المخصص له دون الهاتف', () async {
      await h.book('C-A', start: at(dayD, '09:00'));
      await h.book('C-B', staff: 'S-B', start: at(dayD, '09:00'));
      await h.as('U-SA');
      final list = await h.ds.listStaffBookings();
      expect(list.length, 1);
      expect(list.single.customerName, 'زبون أ');
      expect(list.single.customerPhone, isNull);
      await expectLater(() => h.ds.listAllBookings(), throwsCode(ErrorCode.forbidden));
    });

    test('AC-STF-02/03 / AC-SEC-09 الإكمال عند النهاية فقط وللمخصص', () async {
      final b = await h.book('C-A', start: at(dayD, '09:00'));
      await h.as('U-SB');
      h.clock.current = at(dayD, '10:00');
      await expectLater(() => h.ds.completeBooking(b.id), throwsCode(ErrorCode.forbidden));
      await h.as('U-SA');
      h.clock.current = at(dayD, '09:29');
      await expectLater(() => h.ds.completeBooking(b.id), throwsCode(ErrorCode.tooEarly));
      h.clock.current = at(dayD, '09:30');
      expect((await h.ds.completeBooking(b.id)).status, BookingStatus.completed);
      await expectLater(() => h.ds.completeBooking(b.id), throwsCode(ErrorCode.invalidState));
      // completed يبقى حاجزاً
      await h.as('C-B');
      h.clock.current = baseNow;
      await expectLater(
        () => h.ds.createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, '09:00')),
        throwsCode(ErrorCode.slotTaken),
      );
    });
  });

  group('الإدارة', () {
    test('AC-ADM-01 فلترة الموظف والتاريخ والحالة', () async {
      await h.book('C-A', start: at(dayD, '09:00'));
      await h.book('C-B', staff: 'S-B', start: at(dayD.addDays(1), '09:00'));
      await h.as('AD-1');
      expect((await h.ds.listAllBookings(const BookingFilter(staffId: 'S-B'))).length, 1);
      expect((await h.ds.listAllBookings(BookingFilter(date: at(dayD, '00:00')))).length, 1);
      expect((await h.ds.listAllBookings(const BookingFilter(status: BookingStatus.cancelled))), isEmpty);
      expect((await h.ds.listAllBookings()).first.customerPhone, isNotNull);
    });

    test('AC-ADM-02 الإحصاءات تطابق المصدر', () async {
      final b = await h.book('C-A', start: at(dayD, '09:00'));
      await h.book('C-B', start: at(dayD, '10:00'));
      await h.as('C-A');
      await h.ds.cancelBooking(b.id);
      await h.as('AD-1');
      final s = await h.ds.adminStats();
      expect(s.byStatus[BookingStatus.confirmed], 1);
      expect(s.byStatus[BookingStatus.cancelled], 1);
      expect(s.total, 2);
    });

    test('AC-ADM-04 / AC-SRV-03 تغييرات D-05 ترفض كلياً مع القائمة', () async {
      await h.book('C-A', start: at(dayD, '09:00'));
      await h.as('AD-1');
      Future<void> expectConflict(Future<Object?> Function() f) async {
        try {
          await f();
          fail('expected conflict');
        } on Object catch (e) {
          expect(e, isA<DataException>().having((x) => x.code, 'code', ErrorCode.conflictFutureBookings));
          expect((e as DataException).affected.length, 1);
        }
      }

      await expectConflict(() => h.ds.adminSetServiceActive('SV-A', false));
      await expectConflict(() => h.ds.adminSetStaffActive('S-A', false));
      await expectConflict(() => h.ds.adminSetStaffService('S-A', 'SV-A', false));
      await expectConflict(() => h.ds.adminUpdateWorkingHours('wh-a${dayD.weekday}', 600, 780));
      await expectConflict(() => h.ds.adminDeleteWorkingHours('wh-a${dayD.weekday}'));
      await expectConflict(() => h.ds.adminAddTimeOff('S-A', at(dayD, '08:00'), at(dayD, '09:15')));
      // لا كتابة جزئية
      final sch = await h.ds.adminStaffSchedule('S-A');
      expect(sch.hours.firstWhere((x) => x.id == 'wh-a${dayD.weekday}').startMinute, 540);
      expect(sch.timeOff.length, 1);
      expect((await h.ds.listServices()).firstWhere((s) => s.id == 'SV-A').isActive, isTrue);
      // غير المتعارض مقبول
      await h.ds.adminSetServiceActive('SV-B', false);
      await h.ds.adminUpdateWorkingHours('wh-a${dayD.weekday}', 540, 720);
    });

    test('AC-STAFF-03 رفض تداخل الدوام والسماح بالتجاور', () async {
      await h.as('AD-1');
      await h.ds.adminAddWorkingHours('S-C', 1, 600, 700);
      await expectLater(() => h.ds.adminAddWorkingHours('S-C', 1, 650, 760), throwsCode(ErrorCode.validation));
      await h.ds.adminAddWorkingHours('S-C', 1, 700, 760);
    });

    test('AC-ADM-05 إجازة متعددة الأيام تحجب الخانات', () async {
      await h.as('AD-1');
      await h.ds.adminAddTimeOff('S-B', at(dayD, '12:15'), at(dayD.addDays(2), '10:00'), reason: 'سفر');
      final d1 = await h.ds.getAvailableSlots(serviceId: 'SV-A', staffId: 'S-B', date: dayD);
      expect(d1.map((s) => formatMinute(ct.localMinuteOf(s.startsAt))).last, '11:30');
      expect(await h.ds.getAvailableSlots(serviceId: 'SV-A', staffId: 'S-B', date: dayD.addDays(1)), isEmpty);
      final d3 = await h.ds.getAvailableSlots(serviceId: 'SV-A', staffId: 'S-B', date: dayD.addDays(2));
      expect(formatMinute(ct.localMinuteOf(d3.first.startsAt)), '10:00');
    });

    test('AC-SEC-07/11/13 غير المدير لا يدير', () async {
      for (final u in ['C-A', 'U-SA']) {
        await h.as(u);
        await expectLater(() => h.ds.adminSetServiceActive('SV-A', false), throwsCode(ErrorCode.forbidden));
        await expectLater(() => h.ds.adminSetStaffActive('S-A', false), throwsCode(ErrorCode.forbidden));
        await expectLater(() => h.ds.adminAddWorkingHours('S-A', 1, 0, 60), throwsCode(ErrorCode.forbidden));
        await expectLater(() => h.ds.adminStats(), throwsCode(ErrorCode.forbidden));
      }
    });

    test('إنشاء طبيب ينشئ حساباً متسقاً بدور staff', () async {
      await h.as('AD-1');
      final st = await h.ds.adminCreateStaff(fullName: 'د. جديد', title: 'عيون', serviceIds: ['SV-A']);
      final acc = (await h.ds.listDemoAccounts()).firstWhere((a) => a.name == 'د. جديد');
      expect(acc.role, Role.staff);
      final s = await h.ds.selectDemoAccount(acc.accountId);
      expect(s.staffId, st.id);
    });
  });

  group('الحفظ والأعطال', () {
    test('AC-DEMO-06 فشل الحفظ لا يترك كتابة جزئية', () async {
      await h.as('C-A');
      h.faults.failWrites = true;
      await expectLater(
        () => h.ds.createBooking(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, '09:00')),
        throwsCode(ErrorCode.persistenceError),
      );
      await Future<void>.delayed(Duration.zero);
      h.faults.failWrites = false;
      expect(await h.ds.listMyBookings(), isEmpty);
      expect(await h.restart().listServices(), isNotEmpty);
    });

    test('AC-UX-02 فشل القراءة ثم النجاح عند إعادة المحاولة', () async {
      h.faults.failReads = true;
      await expectLater(() => h.ds.listServices(), throwsCode(ErrorCode.persistenceError));
      h.faults.failReads = false;
      expect(await h.ds.listServices(), isNotEmpty);
    });

    test('AC-CON-03 / AC-UX-03 فقد الرد: الاستعادة دون حجز مضاعف', () async {
      final repo = BookingRepository(h.ds);
      await h.as('C-A');
      h.faults.loseNextResponse = true;
      final r = await repo.create(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, '09:00'));
      expect(r.recovered, isTrue);
      await expectLater(
        repo.create(serviceId: 'SV-A', staffId: 'S-A', startsAt: at(dayD, '09:00')),
        throwsA(isA<AppFailure>().having((e) => e.code, 'code', ErrorCode.slotTaken)),
      );
      expect((await h.ds.listMyBookings()).length, 1);
    });

    test('AC-DEMO-02 الحجوزات والتعديلات تستمر بعد إعادة التشغيل', () async {
      await h.book('C-A', start: at(dayD, '09:00'));
      final ds2 = h.restart();
      expect((await ds2.currentSession())!.profile.id, 'C-A');
      expect((await ds2.listMyBookings()).length, 1);
    });
  });
}
