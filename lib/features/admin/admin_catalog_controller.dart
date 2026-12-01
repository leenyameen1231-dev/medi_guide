import 'package:get/get.dart';

import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';
import '../catalog/catalog_controller.dart';

/// إدارة الخدمات والأسعار والأطباء (FR-08/09) مع D-05.
class AdminCatalogController extends GetxController {
  AdminCatalogController(this._catalog, this._admin);
  final CatalogRepository _catalog;
  final AdminRepository _admin;

  final state = Rx<AsyncState<CatalogData>>(const AsyncState.loading());

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() => state.load(() async => CatalogData(await _catalog.services(), await _catalog.staff()));

  Future<void> _after() async {
    await load();
    if (Get.isRegistered<CatalogController>()) Get.find<CatalogController>().load();
  }

  Future<void> saveService({
    String? id,
    required String name,
    required String description,
    required int priceMinor,
  }) async {
    if (id == null) {
      await _admin.createService(name, description, priceMinor);
    } else {
      await _admin.updateService(id, name, description, priceMinor);
    }
    await _after();
  }

  Future<void> setServiceActive(Service s, bool active) async {
    await _admin.setServiceActive(s.id, active);
    await _after();
  }

  Future<void> createStaff(
    String name,
    String title,
    List<String> serviceIds, {
    String specialty = 'general',
    String? phone,
    String? password,
  }) async {
    await _admin.createStaff(name, title, serviceIds, specialty: specialty, phone: phone, password: password);
    await _after();
  }

  Future<void> setStaffActive(StaffSummary s, bool active) async {
    await _admin.setStaffActive(s.id, active);
    await _after();
  }
}
