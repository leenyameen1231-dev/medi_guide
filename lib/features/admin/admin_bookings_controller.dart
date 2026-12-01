import 'package:get/get.dart';

import '../../core/clock.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';

/// المدير يرى كل الحجوزات ويفلتر بالطبيب والتاريخ والحالة (FR-20).
class AdminBookingsController extends GetxController {
  AdminBookingsController(this._repo, this._catalog, this._clock);
  final BookingRepository _repo;
  final CatalogRepository _catalog;
  final Clock _clock;

  final state = Rx<AsyncState<List<BookingView>>>(const AsyncState.loading());
  final staff = <StaffSummary>[].obs;

  final staffId = RxnString();
  final date = Rxn<DateTime>();
  final status = Rxn<BookingStatus>();

  DateTime get now => _clock.now();

  @override
  void onInit() {
    super.onInit();
    _loadStaff();
    load();
  }

  Future<void> _loadStaff() async {
    try {
      staff.assignAll(await _catalog.staff());
    } catch (_) {}
  }

  Future<void> load() => state.load(
    () => _repo.allBookings(BookingFilter(staffId: staffId.value, date: date.value, status: status.value)),
  );

  void setStaff(String? id) {
    staffId.value = id;
    load();
  }

  void setDate(DateTime? d) {
    date.value = d;
    load();
  }

  void setStatus(BookingStatus? s) {
    status.value = s;
    load();
  }

  void clearFilters() {
    staffId.value = null;
    date.value = null;
    status.value = null;
    load();
  }

  bool get hasFilters => staffId.value != null || date.value != null || status.value != null;

  /// المدير يلغي قبل البداية فقط وبسبب إلزامي (D-04).
  bool canCancel(Booking b) => b.status == BookingStatus.confirmed && now.isBefore(b.startsAt);
  bool canComplete(Booking b) => b.status == BookingStatus.confirmed && !now.isBefore(b.endsAt);

  Future<void> cancel(String id, String reason) async {
    await _repo.cancel(id, reason: reason);
    await load();
  }

  Future<void> complete(String id) async {
    await _repo.complete(id);
    await load();
  }
}
