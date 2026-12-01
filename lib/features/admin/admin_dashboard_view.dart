import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/models/models.dart';
import '../../shared/widgets.dart';
import '../home/home_shell.dart';
import 'admin_dashboard_controller.dart';

class AdminDashboardView extends GetView<AdminDashboardController> {
  const AdminDashboardView({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Obx(
      () => AsyncView<DashboardData>(
        state: controller.state.value,
        onRetry: controller.load,
        builder: (d) {
          final s = d.stats;
          return RefreshIndicator(
            onRefresh: controller.load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                Text(dateLong(dateOf(controller.now)), style: TextStyle(color: cs.onSurfaceVariant)),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, c) {
                    final w = (c.maxWidth - 10) / 2;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        _Kpi(
                          width: w,
                          label: 'مواعيد اليوم',
                          value: s.todayConfirmed,
                          icon: Icons.today_rounded,
                          color: cs.primary,
                        ),
                        _Kpi(
                          width: w,
                          label: 'مؤكدة قادمة',
                          value: s.upcomingConfirmed,
                          icon: Icons.upcoming_rounded,
                          color: AppColors.confirmed,
                        ),
                        _Kpi(
                          width: w,
                          label: 'أطباء نشطون',
                          value: s.activeStaff,
                          icon: Icons.groups_rounded,
                          color: AppColors.role(Role.staff),
                        ),
                        _Kpi(
                          width: w,
                          label: 'خدمات نشطة',
                          value: s.activeServices,
                          icon: Icons.medical_services_rounded,
                          color: AppColors.role(Role.admin),
                        ),
                      ],
                    );
                  },
                ),
                const SectionTitle('توزيع الحالات'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _StackedBar(counts: s.byStatus, total: s.total),
                        const SizedBox(height: 12),
                        for (final st in BookingStatus.values)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(color: AppColors.status(st), shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 8),
                                Text(st.label),
                                const Spacer(),
                                Text('${s.byStatus[st]}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                SizedBox(
                                  width: 52,
                                  child: Text(
                                    s.total == 0 ? '' : '${(s.byStatus[st]! * 100 / s.total).round()}%',
                                    textAlign: TextAlign.end,
                                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const Divider(),
                        Row(
                          children: [
                            const Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.w700)),
                            const Spacer(),
                            Text('${s.total}', style: const TextStyle(fontWeight: FontWeight.w900)),
                            const SizedBox(width: 52),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SectionTitle('حسب الطبيب'),
                Card(
                  child: Column(
                    children: [
                      for (final e in s.byStaff.entries)
                        ListTile(
                          leading: Avatar(e.key, color: AppColors.role(Role.staff), radius: 18),
                          title: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: _StackedBar(
                              counts: e.value,
                              total: e.value.values.fold(0, (a, b) => a + b),
                              height: 8,
                            ),
                          ),
                          trailing: Text(
                            '${e.value[BookingStatus.confirmed]} / ${e.value[BookingStatus.completed]} / ${e.value[BookingStatus.cancelled]}',
                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'الأرقام: مؤكد / مكتمل / ملغى',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                  ),
                ),
                SectionTitle(
                  'جدول اليوم',
                  trailing: TextButton(onPressed: () => HomeShell.goTo(1), child: const Text('كل الحجوزات')),
                ),
                if (d.today.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('لا مواعيد اليوم.', textAlign: TextAlign.center),
                    ),
                  )
                else
                  for (final v in d.today) ...[BookingCard(view: v, now: controller.now), const SizedBox(height: 8)],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.width, required this.label, required this.value, required this.icon, required this.color});
  final double width;
  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$value', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  Text(
                    label,
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _StackedBar extends StatelessWidget {
  const _StackedBar({required this.counts, required this.total, this.height = 14});
  final Map<BookingStatus, int> counts;
  final int total;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (total == 0) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(height),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            for (final s in BookingStatus.values)
              if (counts[s]! > 0)
                Expanded(
                  flex: counts[s]!,
                  child: Container(color: AppColors.status(s)),
                ),
          ],
        ),
      ),
    );
  }
}
