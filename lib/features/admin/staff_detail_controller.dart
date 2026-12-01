import 'package:get/get.dart';

import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';

class StaffDetailData {
  const StaffDetailData(this.schedule, this.services);
  final StaffSchedule schedule;
  final List<Service> services;
}

/// إدارة دوام وإجازات وخدمات طبيب واحد (FR-09/10، D-05/13/14).
class StaffDetailController extends GetxController {
  StaffDetailController(this._admin, this._catalog, this.staffId);
  final AdminRepository _admin;
  final CatalogRepository _catalog;
  final String staffId;

  final state = Rx<AsyncState<StaffDetailData>>(const AsyncState.loading());

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() =>
      state.load(() async => StaffDetailData(await _admin.schedule(staffId), await _catalog.services()));

  Future<void> _do(Future<Object?> Function() op) async {
    await op();
    await load();
  }

  Future<void> updateInfo(String name, String title, String specialty, ClinicLocation? clinic) =>
      _do(() => _admin.updateStaff(staffId, name, title, specialty: specialty, clinic: clinic));
  Future<void> setLinked(String serviceId, bool linked) =>
      _do(() => _admin.setStaffService(staffId, serviceId, linked));
  Future<void> addHours(int weekday, int start, int end) => _do(() => _admin.addHours(staffId, weekday, start, end));
  Future<void> updateHours(WorkingHours h, int start, int end) => _do(() => _admin.updateHours(h.id, start, end));
  Future<void> deleteHours(WorkingHours h) => _do(() => _admin.deleteHours(h.id));
  Future<void> addTimeOff(DateTime s, DateTime e, String? reason) =>
      _do(() => _admin.addTimeOff(staffId, s, e, reason));
  Future<void> deleteTimeOff(StaffTimeOff t) => _do(() => _admin.deleteTimeOff(t.id));
}
