import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../shared/widgets.dart';
import '../visit_notes/visit_notes.dart';
import 'staff_bookings_controller.dart';

class StaffBookingsView extends GetView<StaffBookingsController> {
  const StaffBookingsView({super.key});

  static const _labels = {
    StaffTab.today: 'اليوم',
    StaffTab.pending: 'بانتظار الإكمال',
    StaffTab.upcoming: 'القادمة',
    StaffTab.history: 'السجل',
  };

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => AsyncView<List<BookingView>>(
        state: controller.state.value,
        onRetry: controller.load,
        builder: (all) => Column(
          children: [
            _StatsStrip(all: all),
            SizedBox(
              height: 52,
              child: Obx(
                () => ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  children: [
                    for (final t in StaffTab.values) ...[
                      ChoiceChip(
                        label: Text('${_labels[t]} (${controller.filter(all, t).length})'),
                        selected: controller.tab.value == t,
                        onSelected: (_) => controller.tab.value = t,
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              child: Obx(() {
                final list = controller.filter(all, controller.tab.value);
                if (list.isEmpty) {
                  return const EmptyState(icon: Icons.event_available_outlined, title: 'لا مواعيد في هذا القسم');
                }
                return RefreshIndicator(
                  onRefresh: controller.load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _card(list[i]),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(BookingView v) {
    final b = v.booking;
    final actions = <Widget>[];
    if (b.status == BookingStatus.confirmed) {
      final can = controller.canComplete(b);
      actions.add(
        BusyButton(
          label: can ? 'تمت المعاينة' : 'يُكمل بعد انتهاء الموعد',
          icon: Icons.task_alt_rounded,
          tonal: true,
          onPressed: can
              ? () async {
                  try {
                    await controller.complete(b.id);
                    showSuccess('تم تسجيل الموعد كمكتمل.');
                  } catch (e) {
                    showError(e);
                    controller.load();
                  }
                }
              : null,
        ),
      );
    }
    if (b.status != BookingStatus.cancelled && !controller.now.isBefore(b.startsAt)) {
      actions.insert(
        0,
        BusyButton(
          label: v.hasNote ? 'تعديل ملاحظات الزيارة' : 'ملاحظات الزيارة',
          icon: Icons.edit_note_rounded,
          tonal: true,
          onPressed: () async {
            if (await showVisitNoteEditor(v)) await controller.load();
          },
        ),
      );
    }
    return BookingCard(view: v, now: controller.now, actions: actions, showStaff: false);
  }
}

class _StatsStrip extends GetView<StaffBookingsController> {
  const _StatsStrip({required this.all});
  final List<BookingView> all;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget tile(String label, int value, IconData icon) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Column(
          children: [
            Icon(icon, color: cs.primary, size: 20),
            Text('$value', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            Text(label, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          tile('اليوم', controller.filter(all, StaffTab.today).length, Icons.today_rounded),
          const SizedBox(width: 8),
          tile('قادمة', controller.filter(all, StaffTab.upcoming).length, Icons.upcoming_rounded),
          const SizedBox(width: 8),
          tile('مكتملة', all.where((v) => v.status == BookingStatus.completed).length, Icons.task_alt_rounded),
        ],
      ),
    );
  }
}
