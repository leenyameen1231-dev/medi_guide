import 'package:get/get.dart';

import '../../core/center_time.dart';
import '../../core/clock.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';

enum StaffTab { today, pending, upcoming, history }

/// الطبيب يرى المخصص له فقط ويكمل بعد النهاية (FR-18/19).
class StaffBookingsController extends GetxController {
  StaffBookingsController(this._repo, this._clock);
  final BookingRepository _repo;
  final Clock _clock;

  final state = Rx<AsyncState<List<BookingView>>>(const AsyncState.loading());
  final tab = StaffTab.today.obs;

  DateTime get now => _clock.now();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() => state.load(_repo.staffBookings);

  List<BookingView> filter(List<BookingView> all, StaffTab t) {
    final n = now;
    final today = CenterTime.instance.today(n);
    final list = all.where((v) {
      final b = v.booking;
      return switch (t) {
        StaffTab.today => CenterTime.instance.localDateOf(b.startsAt) == today && b.status != BookingStatus.cancelled,
        StaffTab.pending => canComplete(b),
        StaffTab.upcoming => b.status == BookingStatus.confirmed && b.startsAt.isAfter(n),
        StaffTab.history => b.status != BookingStatus.confirmed,
      };
    }).toList();
    if (t == StaffTab.history) list.sort((a, b) => b.booking.startsAt.compareTo(a.booking.startsAt));
    return list;
  }

  bool canComplete(Booking b) => b.status == BookingStatus.confirmed && !now.isBefore(b.endsAt);

  Future<void> complete(String id) async {
    await _repo.complete(id);
    await load();
  }
}
