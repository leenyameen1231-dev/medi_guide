import 'package:get/get.dart';

import '../core/center_time.dart';
import '../core/clock.dart';
import '../data/ai/symptom_ai.dart';
import '../data/location/location_service.dart';
import '../data/remote/remote_data_source.dart';
import '../data/remote/server_config.dart';
import '../data/repositories.dart';
import '../data/source/data_source.dart';
import '../data/source/local_fake_data_source.dart';
import '../data/storage/storage.dart';
import '../features/auth/session_controller.dart';
import '../features/doctors/location_controller.dart';
import '../features/doctors/favorites_controller.dart';
import 'routes.dart';
import 'theme.dart';

/// View → ViewModel → Repository → DataSource (السيرفر المشترك أو النسخة المحلية).
/// بدون config (الاختبارات) تُستخدم النسخة المحلية.
void registerDependencies({KeyValueStore? store, Clock? clock, FaultInjector? faults, ServerConfig? config}) {
  CenterTime.instance; // تهيئة قاعدة IANA مبكراً
  final c = clock ?? const SystemClock();
  final f = faults ?? FaultInjector();
  final cfg = config ?? ServerConfig.memory();

  Get.put<Clock>(c, permanent: true);
  Get.put<FaultInjector>(f, permanent: true);
  Get.put<ServerConfig>(cfg, permanent: true);
  Get.put<KeyValueStore>(store ?? SharedPrefsStore(), permanent: true);
  _putRepositories(useServer: config != null && cfg.mode == BackendMode.server);
  Get.put(SessionController(), permanent: true);
  Get.put(ThemeController(), permanent: true);
  Get.put(FavoritesController(), permanent: true);
  Get.put(SymptomAiClient(config: cfg), permanent: true);
  Get.put(LocationController(LocationService()), permanent: true);
}

void _putRepositories({required bool useServer}) {
  final DataSource ds = useServer
      ? RemoteDataSource(Get.find<ServerConfig>())
      : LocalFakeDataSource(
          store: Get.find<KeyValueStore>(),
          clock: Get.find<Clock>(),
          faults: Get.find<FaultInjector>(),
        );
  Get.put<DataSource>(ds, permanent: true);
  Get.put(AuthRepository(ds), permanent: true);
  Get.put(CatalogRepository(ds), permanent: true);
  Get.put(BookingRepository(ds), permanent: true);
  Get.put(AdminRepository(ds), permanent: true);
}

/// تبديل مصدر البيانات (السيرفر ↔ الجهاز) دون إعادة تشغيل التطبيق.
Future<void> switchBackend(BackendMode mode) async {
  final cfg = Get.find<ServerConfig>();
  await cfg.setMode(mode);
  Routes.disposeFeatureControllers();
  Get.delete<DataSource>(force: true);
  Get.delete<AuthRepository>(force: true);
  Get.delete<CatalogRepository>(force: true);
  Get.delete<BookingRepository>(force: true);
  Get.delete<AdminRepository>(force: true);
  _putRepositories(useServer: mode == BackendMode.server);
  Get.find<SessionController>().session.value = null;
  Get.offAllNamed(Routes.splash);
}
