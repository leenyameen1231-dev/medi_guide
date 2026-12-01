import 'package:get/get.dart';

import '../../core/clock.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';

class DashboardData {
  const DashboardData(this.stats, this.today);
  final AdminStats stats;
  final List<BookingView> today;
}

/// إحصاءات أعداد الحالات دون تقارير محاسبية (FR-21).
class AdminDashboardController extends GetxController {
  AdminDashboardController(this._admin, this._clock);
  final AdminRepository _admin;
  final Clock _clock;

  final state = Rx<AsyncState<DashboardData>>(const AsyncState.loading());
  DateTime get now => _clock.now();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() => state.load(() async {
    final stats = await _admin.stats();
    final today = await Get.find<BookingRepository>().allBookings(BookingFilter(date: now));
    return DashboardData(stats, today);
  });
}
