import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/center_time.dart';
import '../../core/format.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../shared/widgets.dart';
import 'admin_bookings_controller.dart';

class AdminBookingsView extends GetView<AdminBookingsController> {
  const AdminBookingsView({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Filters(),
        Expanded(
          child: Obx(
            () => AsyncView<List<BookingView>>(
              state: controller.state.value,
              onRetry: controller.load,
              isEmpty: (l) => l.isEmpty,
              emptyIcon: Icons.filter_alt_off_outlined,
              emptyTitle: 'لا حجوزات مطابقة',
              emptyMessage: controller.hasFilters ? 'جرّب تعديل الفلاتر.' : null,
              builder: (list) => RefreshIndicator(
                onRefresh: controller.load,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                  itemCount: list.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => i == 0
                      ? Text(
                          '${list.length} حجز',
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                        )
                      : _card(list[i - 1]),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(BookingView v) {
    final b = v.booking;
    final actions = <Widget>[
      if (controller.canComplete(b))
        BusyButton(
          label: 'إكمال',
          icon: Icons.task_alt_rounded,
          tonal: true,
          onPressed: () async {
            try {
              await controller.complete(b.id);
              showSuccess('تم إكمال الحجز.');
            } catch (e) {
              showError(e);
            }
          },
        ),
      if (controller.canCancel(b))
        BusyButton(
          label: 'إلغاء إداري',
          icon: Icons.cancel_outlined,
          danger: true,
          onPressed: () async {
            final reason = await textDialog(
              title: 'إلغاء الحجز ${b.id}',
              message: '${v.serviceName} — ${v.customerName}\n${dateTimeLong(b.startsAt)}',
              label: 'سبب الإلغاء (إلزامي)',
              required: true,
              confirm: 'إلغاء الحجز',
              danger: true,
            );
            if (reason == null) return;
            try {
              await controller.cancel(b.id, reason);
              showSuccess('تم إلغاء الحجز وتسجيل السبب.');
            } catch (e) {
              showError(e);
              controller.load();
            }
          },
        ),
    ];
    return BookingCard(view: v, now: controller.now, actions: actions);
  }
}

class _Filters extends GetView<AdminBookingsController> {
  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final staffName = controller.staff.where((s) => s.id == controller.staffId.value).firstOrNull?.name;
      final d = controller.date.value;
      final st = controller.status.value;
      return SizedBox(
        height: 56,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          children: [
            _chip(
              context,
              icon: Icons.person_search_rounded,
              label: staffName ?? 'كل الأطباء',
              active: staffName != null,
              onTap: () => _pick<String?>(context, 'الطبيب', {
                null: 'كل الأطباء',
                for (final s in controller.staff) s.id: s.name,
              }, controller.setStaff),
            ),
            _chip(
              context,
              icon: Icons.calendar_month_rounded,
              label: d == null ? 'كل الأيام' : dateShort(dateOf(d)),
              active: d != null,
              onTap: () async {
                final today = CenterTime.instance.today(controller.now);
                final init = d == null ? today : dateOf(d);
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTime(init.year, init.month, init.day),
                  firstDate: DateTime(today.year - 1),
                  lastDate: DateTime(today.year + 1, 12, 31),
                  helpText: 'اختر اليوم',
                );
                if (picked != null) {
                  controller.setDate(
                    CenterTime.instance.localToUtc(LocalDate(picked.year, picked.month, picked.day), 12 * 60),
                  );
                }
              },
              onClear: d == null ? null : () => controller.setDate(null),
            ),
            _chip(
              context,
              icon: Icons.flag_rounded,
              label: st?.label ?? 'كل الحالات',
              active: st != null,
              onTap: () => _pick<BookingStatus?>(context, 'الحالة', {
                null: 'كل الحالات',
                for (final s in BookingStatus.values) s: s.label,
              }, controller.setStatus),
            ),
            if (controller.hasFilters)
              TextButton.icon(
                onPressed: controller.clearFilters,
                icon: const Icon(Icons.clear_all_rounded),
                label: const Text('مسح'),
              ),
          ],
        ),
      );
    });
  }

  Widget _chip(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: InputChip(
        avatar: Icon(icon, size: 18),
        label: Text(label),
        selected: active,
        onPressed: onTap,
        onDeleted: onClear,
        showCheckmark: false,
      ),
    );
  }

  Future<void> _pick<T>(BuildContext context, String title, Map<T, String> options, void Function(T) onPick) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            for (final e in options.entries)
              ListTile(
                title: Text(e.value),
                onTap: () {
                  Navigator.pop(context);
                  onPick(e.key);
                },
              ),
          ],
        ),
      ),
    );
  }
}
