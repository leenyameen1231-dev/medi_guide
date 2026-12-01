import 'dart:async';

import 'package:get/get.dart';

import '../../core/local_notifications.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../auth/session_controller.dart';

/// تنبيهات السيرفر (موعد فضي، ملاحظات زيارة، إلغاء). تُحدَّث كل دقيقة والتطبيق مفتوح،
/// وكل تنبيه جديد يظهر أيضاً كإشعار على الموبايل.
class NotificationsController extends GetxController {
  NotificationsController(this._repo);
  final BookingRepository _repo;

  final items = <AppNotification>[].obs;
  final loading = false.obs;
  Timer? _timer;
  final Set<String> _announced = {};
  bool _first = true;

  int get unread => items.where((n) => !n.read).length;

  @override
  void onInit() {
    super.onInit();
    refreshNow();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => refreshNow());
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }

  Future<void> refreshNow() async {
    if (Get.find<SessionController>().isGuest) return;
    loading.value = true;
    try {
      final list = await _repo.notifications();
      items.assignAll(list);
      for (final n in list.where((n) => !n.read)) {
        // أول تحميل: لا نكرر إشعارات قديمة، بل نعلّمها فقط.
        if (_announced.add(n.id) && !_first) {
          await LocalNotifications.show(n.id.hashCode & 0x0fffffff, n.title, n.body, payload: 'notification:${n.id}');
        }
      }
      _first = false;
    } catch (_) {
      // التنبيهات ثانوية: لا نعرض خطأ هنا.
    } finally {
      loading.value = false;
    }
  }

  Future<void> markAllRead() async {
    if (unread == 0) return;
    try {
      await _repo.markNotificationsRead();
      await refreshNow();
    } catch (_) {}
  }
}
