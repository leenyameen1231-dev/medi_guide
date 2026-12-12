import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../data/models/models.dart';
import '../../shared/widgets.dart';
import '../admin/admin_bookings_view.dart';
import '../admin/admin_catalog_view.dart';
import '../admin/admin_dashboard_view.dart';
import '../auth/session_controller.dart';
import '../auth/splash_view.dart';
import '../catalog/catalog_view.dart';
import '../chat/chat_views.dart';
import '../my_bookings/my_bookings_view.dart';
import '../notifications/notifications_view.dart';
import '../profile/profile_view.dart';
import '../staff/staff_bookings_view.dart';
import '../symptoms/symptoms_view.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon, this.title, this.body, {this.chat = false});
  final bool chat;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String title;
  final Widget body;
}

/// واجهة حسب الدور (FR-05). الصلاحيات الحقيقية تُفحص في المصدر أيضاً.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  static final _index = 0.obs;
  static void goTo(int i) => _index.value = i;

  /// فهرس تبويب تحليل الأعراض (للزائر والمراجع).
  static const symptomsTab = 1;

  /// فهرس تبويب «مواعيدي» للمراجع.
  static const myBookingsTab = 2;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final session = Get.find<SessionController>();

  @override
  void initState() {
    super.initState();
    HomeShell._index.value = 0;
  }

  List<_Tab> _tabs(Role? role) => switch (role) {
    null => const [
      _Tab('الخدمات', Icons.local_hospital_outlined, Icons.local_hospital_rounded, 'Med Guide', CatalogView()),
      _Tab(
        'الأعراض',
        Icons.health_and_safety_outlined,
        Icons.health_and_safety_rounded,
        'تحليل الأعراض',
        SymptomsView(),
      ),
      _Tab('حسابي', Icons.person_outline_rounded, Icons.person_rounded, 'حسابي', ProfileView()),
    ],
    Role.customer => const [
      _Tab('الرئيسية', Icons.home_outlined, Icons.home_rounded, 'Med Guide', CatalogView()),
      _Tab(
        'الأعراض',
        Icons.health_and_safety_outlined,
        Icons.health_and_safety_rounded,
        'تحليل الأعراض',
        SymptomsView(),
      ),
      _Tab('مواعيدي', Icons.event_note_outlined, Icons.event_note_rounded, 'مواعيدي', MyBookingsView()),
      _Tab(
        'الرسائل',
        Icons.forum_outlined,
        Icons.forum_rounded,
        'الرسائل',
        ConversationsView(),
        chat: true,
      ),
      _Tab('حسابي', Icons.person_outline_rounded, Icons.person_rounded, 'حسابي', ProfileView()),
    ],
    Role.staff => const [
      _Tab('جدولي', Icons.calendar_today_outlined, Icons.calendar_today_rounded, 'جدول مواعيدي', StaffBookingsView()),
      _Tab(
        'الرسائل',
        Icons.forum_outlined,
        Icons.forum_rounded,
        'الرسائل',
        ConversationsView(),
        chat: true,
      ),
      _Tab('المركز', Icons.local_hospital_outlined, Icons.local_hospital_rounded, 'خدمات المركز', CatalogView()),
      _Tab('حسابي', Icons.person_outline_rounded, Icons.person_rounded, 'حسابي', ProfileView()),
    ],
    Role.admin => const [
      _Tab(
        'اللوحة',
        Icons.space_dashboard_outlined,
        Icons.space_dashboard_rounded,
        'لوحة التحكم',
        AdminDashboardView(),
      ),
      _Tab('الحجوزات', Icons.event_note_outlined, Icons.event_note_rounded, 'كل الحجوزات', AdminBookingsView()),
      _Tab('الإدارة', Icons.tune_outlined, Icons.tune_rounded, 'إدارة المركز', AdminCatalogView()),
      _Tab('حسابي', Icons.person_outline_rounded, Icons.person_rounded, 'حسابي', ProfileView()),
    ],
  };

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final info = session.session.value;
      final tabs = _tabs(info?.role);
      final i = HomeShell._index.value.clamp(0, tabs.length - 1);
      final wide = MediaQuery.sizeOf(context).width >= 840;
      final body = IndexedStack(index: i, children: [for (final t in tabs) t.body]);

      return Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              if (i == 0) ...[const AppLogo(size: 30), const SizedBox(width: 10)],
              Flexible(child: Text(tabs[i].title, overflow: TextOverflow.ellipsis)),
            ],
          ),
          actions: [
            if (info != null) const NotificationsBell(),
            if (info == null)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: FilledButton.tonal(onPressed: session.switchAccount, child: const Text('دخول')),
              )
            else
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: Tooltip(
                  message: '${info.profile.fullName} • ${info.role.label}',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => HomeShell.goTo(tabs.length - 1),
                    child: Avatar(info.profile.fullName, color: AppColors.role(info.role), radius: 17),
                  ),
                ),
              ),
          ],
        ),
        body: wide
            ? Row(
                children: [
                  NavigationRail(
                    selectedIndex: i,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: HomeShell.goTo,
                    destinations: [
                      for (final t in tabs)
                        NavigationRailDestination(
                          icon: _TabIcon(t.icon, chat: t.chat),
                          selectedIcon: _TabIcon(t.selectedIcon, chat: t.chat),
                          label: Text(t.label),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: body),
                    ),
                  ),
                ],
              )
            : body,
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: i,
                onDestinationSelected: HomeShell.goTo,
                destinations: [
                  for (final t in tabs)
                    NavigationDestination(
                      icon: _TabIcon(t.icon, chat: t.chat),
                      selectedIcon: _TabIcon(t.selectedIcon, chat: t.chat),
                      label: t.label,
                    ),
                ],
              ),
      );
    });
  }
}

/// أيقونة تبويب مع عدد الرسائل غير المقروءة.
class _TabIcon extends StatelessWidget {
  const _TabIcon(this.icon, {this.chat = false});
  final IconData icon;
  final bool chat;

  @override
  Widget build(BuildContext context) {
    if (!chat || !Get.isRegistered<ChatListController>()) return Icon(icon);
    final c = Get.find<ChatListController>();
    return Obx(() {
      final n = c.unread;
      return Badge(
        isLabelVisible: n > 0,
        backgroundColor: AppColors.gold,
        textColor: AppColors.navyDeep,
        label: Text('$n'),
        child: Icon(icon),
      );
    });
  }
}
