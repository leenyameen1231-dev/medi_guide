import 'package:get/get.dart';

import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../core/clock.dart';
import '../../data/repositories.dart';
import '../auth/session_controller.dart';
import '../../shared/async_state.dart';

class CatalogData {
  const CatalogData(this.services, this.staff);
  final List<Service> services;
  final List<StaffSummary> staff;

  List<StaffSummary> staffFor(String serviceId) => staff.where((s) => s.serviceIds.contains(serviceId)).toList();
  List<Service> servicesOf(StaffSummary st) =>
      services.where((s) => s.isActive && st.serviceIds.contains(s.id)).toList();
}

/// الكتالوج النشط للجميع بما فيهم الزائر (FR-06/07، D-08).
class CatalogController extends GetxController {
  CatalogController(this._repo);
  final CatalogRepository _repo;

  final state = Rx<AsyncState<CatalogData>>(const AsyncState.loading());
  final query = ''.obs;

  /// أقرب موعد متاح لكل طبيب (null = لا مواعيد خلال الأفق).
  final nextSlots = <String, DateTime?>{}.obs;
  final slotsLoaded = false.obs;

  /// موعد المراجع القادم لبطاقة الرئيسية.
  final nextBooking = Rxn<BookingView>();

  /// فلاتر قائمة الأطباء.
  final favOnly = false.obs;
  final topRated = false.obs;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    await state.load(() async {
      final services = (await _repo.services()).where((s) => s.isActive).toList();
      final staff = (await _repo.staff()).where((s) => s.isActive).toList();
      return CatalogData(services, staff);
    });
    await loadNextSlots();
    await loadNextBooking();
  }

  Future<void> loadNextBooking() async {
    if (Get.find<SessionController>().role != Role.customer) {
      nextBooking.value = null;
      return;
    }
    try {
      final now = Get.find<Clock>().now();
      final mine = await Get.find<BookingRepository>().myBookings();
      final upcoming = mine.where((v) => v.status == BookingStatus.confirmed && v.booking.endsAt.isAfter(now)).toList()
        ..sort((a, b) => a.booking.startsAt.compareTo(b.booking.startsAt));
      nextBooking.value = upcoming.firstOrNull;
    } catch (_) {
      nextBooking.value = null;
    }
  }

  Future<void> loadNextSlots() async {
    final staff = state.value.data?.staff;
    if (staff == null) return;
    final booking = Get.find<BookingRepository>();
    final result = <String, DateTime?>{};
    for (final st in staff) {
      try {
        final days = await booking.staffAvailability(st.id);
        result[st.id] = days.expand((d) => d.slots).firstOrNull?.startsAt;
      } catch (_) {
        result[st.id] = null;
      }
    }
    nextSlots.assignAll(result);
    slotsLoaded.value = true;
  }

  bool _match(String text) => query.value.trim().isEmpty || text.contains(query.value.trim());

  List<Service> filteredServices(CatalogData d) =>
      d.services.where((s) => _match(s.name) || _match(s.description)).toList();

  List<StaffSummary> filteredStaff(CatalogData d) => d.staff.where((s) => _match(s.name) || _match(s.title)).toList();
}
