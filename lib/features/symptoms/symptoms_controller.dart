import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../data/ai/symptom_ai.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../doctors/location_controller.dart';
import '../doctors/recommendation.dart';

/// تحليل الأعراض بالذكاء الاصطناعي ثم ترشيح الأطباء الأنسب والأقرب.
class SymptomsController extends GetxController {
  SymptomsController(this._ai, this._catalog, this._booking, this._location);
  final SymptomAiClient _ai;
  final CatalogRepository _catalog;
  final BookingRepository _booking;
  final LocationController _location;

  final text = TextEditingController();
  final age = TextEditingController();
  final sex = RxnString(); // male | female
  final duration = RxnString();

  final analyzing = false.obs;
  final error = RxnString();
  final analysis = Rxn<SymptomAnalysis>();
  final recommendations = <DoctorRecommendation>[].obs;
  final missingSpecialties = <String>[].obs;
  final consentGiven = false.obs;
  final demoMode = false.obs;
  final offerDemo = false.obs;

  static const quickSymptoms = [
    'حرارة',
    'سعال',
    'صداع',
    'ألم في البطن',
    'ألم أسنان',
    'طفح جلدي',
    'ألم في الصدر',
    'دوخة',
    'ألم في الظهر',
    'احمرار في العين',
    'ألم في الأذن',
    'ألم في الحلق',
    'ألم في الركبة',
    'خفقان',
  ];

  static const durations = ['اليوم', 'يومان أو ثلاثة', 'أسبوع تقريباً', 'أكثر من أسبوع', 'أكثر من شهر'];

  List<StaffSummary> _doctors = [];
  final Map<String, DateTime?> _nextSlots = {};

  void addQuick(String s) {
    final t = text.text.trim();
    text.text = t.isEmpty ? s : (t.contains(s) ? t : '$t، $s');
    text.selection = TextSelection.collapsed(offset: text.text.length);
  }

  void reset() {
    analysis.value = null;
    recommendations.clear();
    missingSpecialties.clear();
    error.value = null;
  }

  Future<void> analyze() async {
    if (analyzing.value) return;
    final symptoms = text.text.trim();
    if (symptoms.length < 3) {
      error.value = 'اكتب وصفاً لما تشعر به (3 أحرف على الأقل).';
      return;
    }
    final ageValue = int.tryParse(age.text.trim());
    if (age.text.trim().isNotEmpty && (ageValue == null || ageValue < 0 || ageValue > 120)) {
      error.value = 'العمر غير صحيح.';
      return;
    }
    analyzing.value = true;
    error.value = null;
    offerDemo.value = false;
    analysis.value = null;
    recommendations.clear();
    _nextSlots.clear();
    try {
      _doctors = (await _catalog.staff()).where((s) => s.isActive).toList();
      final available = _doctors.map((d) => d.specialty).toSet();
      final result = await _ai.analyze(
        SymptomRequest(symptoms: symptoms, age: ageValue, sex: sex.value, duration: duration.value),
        availableSpecialties: available,
      );
      analysis.value = result;
      await _recommend(result, available);
    } on AiFailure catch (e) {
      error.value = e.message;
      offerDemo.value = e.serverUnavailable;
    } catch (e) {
      error.value = 'حدث خطأ غير متوقع. حاول مجدداً.';
    } finally {
      analyzing.value = false;
    }
  }

  Future<void> _recommend(SymptomAnalysis a, Set<String> available) async {
    missingSpecialties.assignAll(a.specialties.map((s) => s.id).where((id) => !available.contains(id)));
    final relevant = _doctors.where((d) => a.specialties.any((p) => p.id == d.specialty));
    for (final d in relevant) {
      if (_nextSlots.containsKey(d.id)) continue;
      try {
        final days = await _booking.staffAvailability(d.id);
        _nextSlots[d.id] = days.expand((x) => x.slots).firstOrNull?.startsAt;
      } catch (_) {
        _nextSlots[d.id] = null;
      }
    }
    _rerank();
  }

  /// يُستدعى أيضاً عند تغيّر موقع المريض.
  void _rerank() {
    final a = analysis.value;
    if (a == null) return;
    recommendations.assignAll(
      rankDoctors(doctors: _doctors, picks: a.specialties, distance: _location.distanceTo, nextSlots: _nextSlots),
    );
  }

  Future<void> setDemoMode(bool v) async {
    demoMode.value = v;
    offerDemo.value = false;
    await _ai.setDemoMode(v);
  }

  /// يفعّل الوضع التجريبي ويعيد التحليل فوراً.
  Future<void> switchToDemoAndRetry() async {
    await setDemoMode(true);
    await analyze();
  }

  @override
  void onInit() {
    super.onInit();
    _ai.demoMode().then((v) => demoMode.value = v);
    ever(_location.location, (_) => _rerank());
  }

  @override
  void onClose() {
    text.dispose();
    age.dispose();
    super.onClose();
  }
}
