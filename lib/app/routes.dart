import 'package:get/get.dart';

import '../features/chat/chat_views.dart';
import '../features/admin/admin_bookings_controller.dart';
import '../features/admin/admin_catalog_controller.dart';
import '../features/admin/admin_dashboard_controller.dart';
import '../features/admin/staff_detail_controller.dart';
import '../features/admin/staff_detail_view.dart';
import '../features/auth/account_picker_view.dart';
import '../features/auth/splash_view.dart';
import '../features/booking/booking_flow_controller.dart';
import '../features/booking/booking_flow_view.dart';
import '../features/catalog/catalog_controller.dart';
import '../features/home/home_shell.dart';
import '../features/my_bookings/my_bookings_controller.dart';
import '../features/notifications/notifications_controller.dart';
import '../features/onboarding/onboarding_view.dart';
import '../features/profile/dev_tools_view.dart';
import '../features/staff/staff_bookings_controller.dart';
import '../features/symptoms/symptoms_controller.dart';

abstract class Routes {
  static const splash = '/';
  static const accounts = '/accounts';
  static const home = '/home';
  static const book = '/book';
  static const staffDetail = '/admin/staff';
  static const devTools = '/dev-tools';
  static const welcome = '/welcome';

  static final pages = [
    GetPage(name: splash, page: () => const SplashView()),
    GetPage(name: accounts, page: () => const AccountPickerView(), transition: Transition.fadeIn),
    GetPage(name: home, page: () => const HomeShell(), binding: HomeBinding(), transition: Transition.fadeIn),
    GetPage(
      name: book,
      page: () => const BookingFlowView(),
      binding: BindingsBuilder(() {
        Get.put(BookingFlowController(Get.find(), Get.find(), Get.find()));
      }),
    ),
    GetPage(
      name: staffDetail,
      page: () => const StaffDetailView(),
      binding: BindingsBuilder(() {
        Get.put(StaffDetailController(Get.find(), Get.find(), Get.arguments as String));
      }),
    ),
    GetPage(name: devTools, page: () => const DevToolsView()),
    GetPage(name: welcome, page: () => const OnboardingView(), transition: Transition.fadeIn),
  ];

  /// يحذف ViewModels المرتبطة بالحساب عند التبديل (AC-DEMO-01).
  static void disposeFeatureControllers() {
    Get.delete<CatalogController>(force: true);
    Get.delete<MyBookingsController>(force: true);
    Get.delete<StaffBookingsController>(force: true);
    Get.delete<AdminDashboardController>(force: true);
    Get.delete<AdminBookingsController>(force: true);
    Get.delete<AdminCatalogController>(force: true);
    Get.delete<BookingFlowController>(force: true);
    Get.delete<StaffDetailController>(force: true);
    Get.delete<SymptomsController>(force: true);
    Get.delete<NotificationsController>(force: true);
    Get.delete<ChatListController>(force: true);
  }
}

class HomeBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() => CatalogController(Get.find()), fenix: true);
    Get.lazyPut(() => MyBookingsController(Get.find(), Get.find()), fenix: true);
    Get.lazyPut(() => StaffBookingsController(Get.find(), Get.find()), fenix: true);
    Get.lazyPut(() => AdminDashboardController(Get.find(), Get.find()), fenix: true);
    Get.lazyPut(() => AdminBookingsController(Get.find(), Get.find(), Get.find()), fenix: true);
    Get.lazyPut(() => AdminCatalogController(Get.find(), Get.find()), fenix: true);
    Get.lazyPut(() => SymptomsController(Get.find(), Get.find(), Get.find(), Get.find()), fenix: true);
    Get.lazyPut(() => NotificationsController(Get.find()), fenix: true);
    Get.lazyPut(() => ChatListController(Get.find()), fenix: true);
  }
}
