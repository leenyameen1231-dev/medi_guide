import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/models/models.dart';
import '../data/models/views.dart';
import 'center_time.dart';
import 'format.dart';

/// إشعارات الموبايل المحلية: تذكير بالمواعيد، وعرض تنبيهات السيرفر.
/// تعمل على أندرويد فقط؛ على المتصفح لا تفعل شيئاً.
class LocalNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static void Function(String? payload)? onTap;

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'mawidi_main',
      'المواعيد والتنبيهات',
      channelDescription: 'تذكير بالمواعيد وتنبيهات المواعيد المتاحة',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static Future<void> init() async {
    if (!supported || _ready) return;
    try {
      CenterTime.instance; // تهيئة قاعدة المناطق الزمنية
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
        onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {
      // الإشعارات ميزة إضافية: فشلها لا يعطل التطبيق.
    }
  }

  static Future<void> show(int id, String title, String body, {String? payload}) async {
    if (!_ready) return;
    try {
      await _plugin.show(id: id, title: title, body: body, notificationDetails: _details, payload: payload);
    } catch (_) {}
  }

  /// معرّف ثابت لكل تذكير: (رقم الحجز، نوع التذكير).
  static int _reminderId(String bookingId, int kind) => (bookingId.hashCode & 0x0fffffff) * 4 + kind;

  /// يجدول تذكيرين لكل موعد قادم (قبل يوم وقبل ساعتين) ويلغي تذكيرات المواعيد الملغاة.
  static Future<void> syncReminders(List<BookingView> mine, DateTime nowUtc) async {
    if (!_ready) return;
    for (final v in mine) {
      final b = v.booking;
      final ids = [_reminderId(b.id, 0), _reminderId(b.id, 1)];
      if (b.status != BookingStatus.confirmed || !b.startsAt.isAfter(nowUtc)) {
        for (final id in ids) {
          try {
            await _plugin.cancel(id: id);
          } catch (_) {}
        }
        continue;
      }
      final who = v.patientName == null ? 'موعدك' : 'موعد ${v.patientName}';
      final reminders = [
        (ids[0], b.startsAt.subtract(const Duration(days: 1)), 'تذكير: $who غداً'),
        (ids[1], b.startsAt.subtract(const Duration(hours: 2)), 'تذكير: $who بعد ساعتين'),
      ];
      for (final (id, at, title) in reminders) {
        if (!at.isAfter(nowUtc)) continue;
        try {
          await _plugin.zonedSchedule(
            id: id,
            scheduledDate: tz.TZDateTime.from(at, tz.UTC),
            notificationDetails: _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: title,
            body: '${v.serviceName} مع ${v.staffName} — ${dateShort(dateOf(b.startsAt))} الساعة ${timeOf(b.startsAt)}',
            payload: 'booking:${b.id}',
          );
        } catch (_) {}
      }
    }
  }
}
