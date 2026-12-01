import 'package:get/get.dart';

import '../../core/clock.dart';
import '../../core/local_notifications.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';
import '../catalog/catalog_controller.dart';

enum MyBookingsTab { upcoming, past, cancelled }

/// حجوزات الزبون مع الفرز والفلترة والإلغاء (FR-16/17).
class MyBookingsController extends GetxController {
  MyBookingsController(this._repo, this._clock);
  final BookingRepository _repo;
  final Clock _clock;

  final state = Rx<AsyncState<List<BookingView>>>(const AsyncState.loading());
  final tab = MyBookingsTab.upcoming.obs;
  final newestFirst = false.obs;

  DateTime get now => _clock.now();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    await state.load(_repo.myBookings);
    final data = state.value.data;
    if (data != null) LocalNotifications.syncReminders(data, now);
  }

  List<BookingView> visible(List<BookingView> all, [MyBookingsTab? forTab]) {
    final t = forTab ?? tab.value;
    final n = now;
    final list = all.where((v) {
      final b = v.booking;
      return switch (t) {
        MyBookingsTab.upcoming => b.status == BookingStatus.confirmed && b.endsAt.isAfter(n),
        MyBookingsTab.past =>
          b.status == BookingStatus.completed || (b.status == BookingStatus.confirmed && !b.endsAt.isAfter(n)),
        MyBookingsTab.cancelled => b.status == BookingStatus.cancelled,
      };
    }).toList();
    final asc = t == MyBookingsTab.upcoming ? !newestFirst.value : newestFirst.value;
    list.sort(
      (a, b) =>
          asc ? a.booking.startsAt.compareTo(b.booking.startsAt) : b.booking.startsAt.compareTo(a.booking.startsAt),
    );
    return list;
  }

  int count(List<BookingView> all, MyBookingsTab t) => visible(all, t).length;

  /// الواجهة تُظهر الإمكانية، والمصدر يعيد الفحص بساعته (BR-09).
  bool canCancel(Booking b) =>
      b.status == BookingStatus.confirmed && !b.startsAt.isBefore(now.add(const Duration(hours: 2)));

  Future<void> cancel(String id, String? reason) async {
    await _repo.cancel(id, reason: reason);
    await load();
    if (Get.isRegistered<CatalogController>()) Get.find<CatalogController>().loadNextBooking();
  }

  Future<void> review(String bookingId, int rating, String? comment) async {
    await _repo.review(bookingId, rating, comment);
    await load();
    if (Get.isRegistered<CatalogController>()) Get.find<CatalogController>().load();
  }
}
