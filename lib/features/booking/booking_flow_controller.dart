import 'package:get/get.dart';

import '../../core/center_time.dart';
import '../../core/clock.dart';
import '../../core/errors.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';
import '../catalog/catalog_controller.dart';
import '../../shared/widgets.dart';
import '../my_bookings/my_bookings_controller.dart';

class BookingArgs {
  const BookingArgs({this.serviceId, this.staffId, this.startsAt});
  final String? serviceId;
  final String? staffId;

  /// موعد مختار مسبقاً (من صفحة الطبيب أو توصيات الأعراض).
  final DateTime? startsAt;
}

enum BookingStep { service, doctor, time, review, done }

/// خطوات الحجز: خدمة ← طبيب ← تاريخ وخانة ← مراجعة ← تأكيد (FR-11..15).
class BookingFlowController extends GetxController {
  BookingFlowController(this._catalog, this._booking, this._clock);
  final CatalogRepository _catalog;
  final BookingRepository _booking;
  final Clock _clock;

  final step = BookingStep.service.obs;
  final services = Rx<AsyncState<List<Service>>>(const AsyncState.loading());
  final doctors = Rx<AsyncState<List<StaffSummary>>>(const AsyncState.loading());
  final slots = Rx<AsyncState<List<Slot>>>(const AsyncState.loading());
  final dayCounts = <LocalDate, int>{}.obs;

  final service = Rxn<Service>();
  final doctor = Rxn<StaffSummary>();
  final date = Rxn<LocalDate>();
  final slot = Rxn<Slot>();

  final submitting = false.obs;

  /// أفراد العائلة ولمن الحجز (null = لصاحب الحساب).
  final family = <FamilyMember>[].obs;
  final dependentId = RxnString();
  final joiningWaitlist = false.obs;
  final submitError = Rxn<AppFailure>();
  final result = Rxn<BookingResult>();

  String? _presetStaffId;
  DateTime? _presetStart;
  int _countsToken = 0;

  DateTime get now => _clock.now();

  List<LocalDate> get dates {
    final today = CenterTime.instance.today(now);
    final last = _booking.lastBookableDate(now);
    return [for (var d = today; !d.isAfter(last); d = d.addDays(1)) d];
  }

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments is BookingArgs ? Get.arguments as BookingArgs : const BookingArgs();
    _presetStaffId = args.staffId;
    _presetStart = args.startsAt;
    loadFamily();
    _start(args.serviceId);
  }

  Future<void> _start(String? serviceId) async {
    await loadServices();
    final list = services.value.data;
    if (serviceId != null && list != null) {
      final s = list.where((x) => x.id == serviceId).firstOrNull;
      if (s != null) await selectService(s);
    }
  }

  Future<void> loadServices() => services.load(() async {
    final all = (await _catalog.services()).where((s) => s.isActive).toList();
    if (_presetStaffId == null) return all;
    final st = (await _catalog.staff()).where((s) => s.id == _presetStaffId).firstOrNull;
    return st == null ? all : all.where((s) => st.serviceIds.contains(s.id)).toList();
  });

  Future<void> selectService(Service s) async {
    service.value = s;
    doctor.value = null;
    slot.value = null;
    step.value = BookingStep.doctor;
    await loadDoctors();
    final preset = doctors.value.data?.where((d) => d.id == _presetStaffId).firstOrNull;
    if (preset != null) await selectDoctor(preset);
  }

  Future<void> loadDoctors() => doctors.load(() => _catalog.eligibleStaff(service.value!.id));

  Future<void> selectDoctor(StaffSummary d) async {
    doctor.value = d;
    slot.value = null;
    step.value = BookingStep.time;
    final preset = _presetStart;
    _presetStart = null;
    final presetDate = preset == null ? null : CenterTime.instance.localDateOf(preset);
    date.value = presetDate != null && dates.contains(presetDate) ? presetDate : dates.first;
    await loadSlots();
    if (preset != null) {
      final match = slots.value.data?.where((s) => s.startsAt.isAtSameMomentAs(preset)).firstOrNull;
      if (match != null) slot.value = match;
    }
    _loadDayCounts();
  }

  /// يحسب عدد الخانات المتاحة لكل يوم في الأفق لتلوين شريط التاريخ.
  Future<void> _loadDayCounts() async {
    final token = ++_countsToken;
    dayCounts.clear();
    final s = service.value, d = doctor.value;
    if (s == null || d == null) return;
    var firstWithSlots = true;
    for (final day in dates) {
      try {
        final list = await _booking.slots(s.id, d.id, day);
        if (token != _countsToken) return;
        dayCounts[day] = list.length;
        // اختيار أول يوم متاح تلقائياً إن كان اليوم الحالي ممتلئاً
        if (firstWithSlots && list.isNotEmpty) {
          firstWithSlots = false;
          if ((slots.value.data?.isEmpty ?? false) && date.value == dates.first && slot.value == null) {
            date.value = day;
            await loadSlots();
          }
        }
      } catch (_) {
        return;
      }
    }
  }

  Future<void> selectDate(LocalDate d) async {
    date.value = d;
    slot.value = null;
    await loadSlots();
  }

  Future<void> loadSlots() => slots.load(() => _booking.slots(service.value!.id, doctor.value!.id, date.value!));

  void selectSlot(Slot s) => slot.value = s;

  void toReview() {
    if (slot.value == null) return;
    submitError.value = null;
    step.value = BookingStep.review;
  }

  /// التوافر استرشادي؛ المصدر يعيد التحقق عند التأكيد (FR-12).
  Future<void> loadFamily() async {
    try {
      family.assignAll(await _booking.family());
    } catch (_) {}
  }

  String? get patientName => family.where((f) => f.id == dependentId.value).firstOrNull?.fullName;

  /// قائمة الانتظار لليوم المختار عند هذا الطبيب.
  Future<void> joinWaitlist() async {
    if (joiningWaitlist.value) return;
    joiningWaitlist.value = true;
    try {
      await _booking.joinWaitlist(doctor.value!.id, service.value!.id, date.value!);
      showSuccess('سنرسل لك تنبيهاً فور توفر موعد عند ${doctor.value!.name} في هذا اليوم.');
    } catch (e) {
      showError(e);
    } finally {
      joiningWaitlist.value = false;
    }
  }

  Future<void> confirm() async {
    if (submitting.value) return;
    submitting.value = true;
    submitError.value = null;
    try {
      result.value = await _booking.create(
        serviceId: service.value!.id,
        staffId: doctor.value!.id,
        startsAt: slot.value!.startsAt,
        dependentId: dependentId.value,
      );
      step.value = BookingStep.done;
      if (Get.isRegistered<MyBookingsController>()) Get.find<MyBookingsController>().load();
      if (Get.isRegistered<CatalogController>()) Get.find<CatalogController>().loadNextBooking();
    } catch (e) {
      final f = AppFailure.wrap(e);
      submitError.value = f;
      if (f.code == ErrorCode.slotTaken || f.code == ErrorCode.invalidSlot || f.code == ErrorCode.staffUnavailable) {
        slot.value = null;
        step.value = BookingStep.time;
        await loadSlots();
        _loadDayCounts();
      }
    } finally {
      submitting.value = false;
    }
  }

  /// يعيد true إذا عولج الرجوع داخلياً.
  bool back() {
    switch (step.value) {
      case BookingStep.service:
      case BookingStep.done:
        return false;
      case BookingStep.doctor:
        step.value = BookingStep.service;
      case BookingStep.time:
        step.value = BookingStep.doctor;
      case BookingStep.review:
        step.value = BookingStep.time;
    }
    return true;
  }
}
