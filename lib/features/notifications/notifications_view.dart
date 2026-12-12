import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';
import '../../shared/widgets.dart';
import '../auth/session_controller.dart';
import '../catalog/catalog_view.dart';
import '../chat/chat_views.dart';
import '../home/home_shell.dart';
import 'notifications_controller.dart';

/// جرس التنبيهات مع عدد غير المقروء.
class NotificationsBell extends StatelessWidget {
  const NotificationsBell({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<NotificationsController>();
    return Obx(() {
      final n = c.unread;
      return IconButton(
        tooltip: 'التنبيهات',
        onPressed: () => Get.to(() => const NotificationsView()),
        icon: Badge(
          isLabelVisible: n > 0,
          backgroundColor: AppColors.gold,
          textColor: AppColors.navyDeep,
          label: Text('$n'),
          child: const Icon(Icons.notifications_none_rounded),
        ),
      );
    });
  }
}

class NotificationsView extends StatefulWidget {
  const NotificationsView({super.key});
  @override
  State<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<NotificationsView> {
  final c = Get.find<NotificationsController>();
  final waitlist = Rx<AsyncState<List<WaitlistEntry>>>(const AsyncState.loading());
  bool get isCustomer => Get.find<SessionController>().role == Role.customer;

  Future<void> _loadWaitlist() => waitlist.load(() => Get.find<BookingRepository>().myWaitlist());

  @override
  void initState() {
    super.initState();
    c.refreshNow().then((_) => c.markAllRead());
    if (isCustomer) _loadWaitlist();
  }

  IconData _icon(String kind) => switch (kind) {
    'waitlist' => Icons.event_available_rounded,
    'visit_note' => Icons.description_rounded,
    'cancelled' => Icons.event_busy_rounded,
    _ => Icons.notifications_rounded,
  };

  void _open(AppNotification n) {
    if (n.kind == 'waitlist') {
      final staffId = n.data['staff_id'] as String?;
      final startsAt = DateTime.tryParse('${n.data['starts_at']}');
      Get.back();
      startBooking(staffId: staffId, serviceId: n.data['service_id'] as String?, startsAt: startsAt?.toUtc());
    } else if (n.kind == 'message') {
      Get.back();
      final customer = Get.find<SessionController>().role == Role.customer;
      HomeShell.goTo(customer ? HomeShell.myBookingsTab + 1 : 1);
      if (Get.isRegistered<ChatListController>()) Get.find<ChatListController>().load();
    } else if (n.kind == 'visit_note' || n.kind == 'cancelled') {
      Get.back();
      HomeShell.goTo(HomeShell.myBookingsTab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('التنبيهات')),
      body: RefreshIndicator(
        onRefresh: () async {
          await c.refreshNow();
          if (isCustomer) await _loadWaitlist();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            if (isCustomer)
              Obx(() {
                final w = waitlist.value.data ?? const [];
                final active = w.where((e) => !e.notified).toList();
                if (active.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionTitle('قائمة انتظاري'),
                    for (final e in active)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const Icon(Icons.hourglass_top_rounded, color: AppColors.gold),
                          title: Text('${e.staffName} — ${e.serviceName}'),
                          subtitle: Text('ننبّهك إذا فضي موعد يوم ${dateLong(e.date)}'),
                          trailing: IconButton(
                            tooltip: 'إلغاء الانتظار',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () async {
                              try {
                                await Get.find<BookingRepository>().leaveWaitlist(e.id);
                                await _loadWaitlist();
                              } catch (err) {
                                showError(err);
                              }
                            },
                          ),
                        ),
                      ),
                  ],
                );
              }),
            const SectionTitle('آخر التنبيهات'),
            Obx(() {
              final list = c.items;
              if (list.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: EmptyState(
                    icon: Icons.notifications_off_outlined,
                    title: 'لا تنبيهات بعد',
                    message: 'نخبرك هنا عند توفر موعد انتظرته، أو عند إضافة طبيبك ملاحظات زيارتك.',
                  ),
                );
              }
              return Column(
                children: [
                  for (final n in list)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      color: n.read ? null : AppColors.gold.withValues(alpha: 0.08),
                      child: ListTile(
                        onTap: () => _open(n),
                        leading: CircleAvatar(
                          backgroundColor: AppColors.gold.withValues(alpha: 0.15),
                          child: Icon(_icon(n.kind), color: AppColors.goldDeep),
                        ),
                        title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(n.body),
                            const SizedBox(height: 2),
                            Text(
                              '${dateShort(dateOf(n.createdAt))} ${timeOf(n.createdAt)}',
                              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                        trailing: n.kind == 'waitlist' ? const Icon(Icons.chevron_left_rounded) : null,
                      ),
                    ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }
}
