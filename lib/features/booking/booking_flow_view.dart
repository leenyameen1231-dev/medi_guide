import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/center_time.dart';
import '../../core/errors.dart';
import '../../core/format.dart';
import '../../core/money.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../shared/widgets.dart';
import '../catalog/catalog_view.dart';
import '../home/home_shell.dart';
import '../family/family_view.dart';
import 'booking_flow_controller.dart';

class BookingFlowView extends GetView<BookingFlowController> {
  const BookingFlowView({super.key});

  static const _titles = {
    BookingStep.service: 'اختر الخدمة',
    BookingStep.doctor: 'اختر الطبيب',
    BookingStep.time: 'اختر الموعد',
    BookingStep.review: 'مراجعة الحجز',
    BookingStep.done: 'تم الحجز',
  };

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final step = controller.step.value;
      return PopScope(
        canPop: step == BookingStep.service || step == BookingStep.done,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) controller.back();
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(_titles[step]!),
            leading: step == BookingStep.done
                ? const SizedBox.shrink()
                : IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () {
                      if (!controller.back()) Get.back();
                    },
                  ),
            bottom: step == BookingStep.done
                ? null
                : PreferredSize(
                    preferredSize: const Size.fromHeight(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: (step.index + 1) / 4, minHeight: 5),
                      ),
                    ),
                  ),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: KeyedSubtree(key: ValueKey(step), child: _body(step)),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _body(BookingStep step) => switch (step) {
    BookingStep.service => const _ServiceStep(),
    BookingStep.doctor => const _DoctorStep(),
    BookingStep.time => const _TimeStep(),
    BookingStep.review => const _ReviewStep(),
    BookingStep.done => const _DoneStep(),
  };
}

class _ServiceStep extends GetView<BookingFlowController> {
  const _ServiceStep();
  @override
  Widget build(BuildContext context) => Obx(
    () => AsyncView<List<Service>>(
      state: controller.services.value,
      onRetry: controller.loadServices,
      isEmpty: (l) => l.isEmpty,
      emptyTitle: 'لا توجد خدمات متاحة',
      builder: (list) => ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final s = list[i];
          return Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              leading: CircleAvatar(child: Icon(serviceIcon(s.id))),
              title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(s.description),
              trailing: Text(
                Money(s.priceMinor).display,
                style: TextStyle(fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.primary),
              ),
              onTap: () => controller.selectService(s),
            ),
          );
        },
      ),
    ),
  );
}

class _DoctorStep extends GetView<BookingFlowController> {
  const _DoctorStep();
  @override
  Widget build(BuildContext context) => Obx(
    () => AsyncView<List<StaffSummary>>(
      state: controller.doctors.value,
      onRetry: controller.loadDoctors,
      isEmpty: (l) => l.isEmpty,
      emptyIcon: Icons.person_off_outlined,
      emptyTitle: 'لا يوجد طبيب متاح لهذه الخدمة',
      emptyMessage: 'جرّب خدمة أخرى.',
      builder: (list) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Summary(service: controller.service.value),
          const SizedBox(height: 12),
          for (final d in list) ...[
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                leading: Avatar(d.name, color: AppColors.role(Role.staff), radius: 24),
                title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(d.title),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => controller.selectDoctor(d),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    ),
  );
}

class _TimeStep extends GetView<BookingFlowController> {
  const _TimeStep();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dates = controller.dates;
    final today = dates.first;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Obx(() => _Summary(service: controller.service.value, doctor: controller.doctor.value)),
        ),
        Obx(() {
          final err = controller.submitError.value;
          if (err == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: _Banner(text: err.message, color: cs.error, icon: Icons.info_rounded),
          );
        }),
        SizedBox(
          height: 100,
          child: Obx(() {
            final sel = controller.date.value;
            final counts = Map.of(controller.dayCounts);
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              scrollDirection: Axis.horizontal,
              itemCount: dates.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final d = dates[i];
                final selected = d == sel;
                final count = counts[d];
                final none = count == 0;
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => controller.selectDate(d),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 62,
                    decoration: BoxDecoration(
                      color: selected
                          ? cs.primary
                          : (none ? cs.surfaceContainerHighest.withValues(alpha: 0.5) : cs.surfaceContainerLowest),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: selected ? cs.primary : cs.outlineVariant),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            d == today ? 'اليوم' : shortDay(d.weekday),
                            style: TextStyle(fontSize: 11.5, color: selected ? Colors.white70 : cs.onSurfaceVariant),
                          ),
                          Text(
                            '${d.day}',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: selected ? Colors.white : (none ? cs.outline : cs.onSurface),
                            ),
                          ),
                          Text(
                            count == null ? '·' : (none ? 'ممتلئ' : '$count متاح'),
                            style: TextStyle(
                              fontSize: 10,
                              color: selected ? Colors.white : (none ? cs.outline : AppColors.completed),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          }),
        ),
        Obx(
          () => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                controller.date.value == null ? '' : dateLong(controller.date.value!),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
        Expanded(
          child: Obx(
            () => AsyncView<List<Slot>>(
              state: controller.slots.value,
              onRetry: controller.loadSlots,
              isEmpty: (l) => l.isEmpty,
              emptyIcon: Icons.event_busy_rounded,
              emptyTitle: 'لا مواعيد متاحة في هذا اليوم',
              emptyMessage: 'اختر يوماً آخر، أو اطلب تنبيهاً إذا فضي موعد في هذا اليوم.',
              emptyAction: Obx(
                () => FilledButton.tonalIcon(
                  onPressed: controller.joiningWaitlist.value ? null : controller.joinWaitlist,
                  icon: const Icon(Icons.notifications_active_rounded),
                  label: const Text('أعلمني إذا فضي موعد'),
                ),
              ),
              builder: (list) => _SlotGrid(slots: list),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Obx(() {
              final s = controller.slot.value;
              return FilledButton(
                onPressed: s == null ? null : controller.toReview,
                child: Text(s == null ? 'اختر وقتاً' : 'متابعة — ${timeOf(s.startsAt)}'),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _SlotGrid extends GetView<BookingFlowController> {
  const _SlotGrid({required this.slots});
  final List<Slot> slots;

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<Slot>>{'صباحاً': [], 'بعد الظهر': [], 'مساءً': []};
    for (final s in slots) {
      final m = CenterTime.instance.localMinuteOf(s.startsAt);
      groups[m < 12 * 60 ? 'صباحاً' : (m < 16 * 60 ? 'بعد الظهر' : 'مساءً')]!.add(s);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      children: [
        for (final e in groups.entries)
          if (e.value.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 8),
              child: Text(e.key, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
            Obx(() {
              final sel = controller.slot.value;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in e.value)
                    ChoiceChip(
                      label: SizedBox(width: 52, child: Text(timeOf(s.startsAt), textAlign: TextAlign.center)),
                      selected: sel?.startsAt == s.startsAt,
                      onSelected: (_) => controller.selectSlot(s),
                    ),
                ],
              );
            }),
          ],
      ],
    );
  }
}

class _ReviewStep extends GetView<BookingFlowController> {
  const _ReviewStep();

  @override
  Widget build(BuildContext context) {
    final s = controller.service.value!;
    final d = controller.doctor.value!;
    final slot = controller.slot.value!;
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Avatar(d.name, color: AppColors.role(Role.staff), radius: 32),
                const SizedBox(height: 8),
                Text(d.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                Text(d.title, style: TextStyle(color: cs.onSurfaceVariant)),
                const Divider(height: 28),
                _row(context, Icons.medical_services_outlined, 'الخدمة', s.name),
                _row(context, Icons.calendar_today_rounded, 'التاريخ', dateLong(dateOf(slot.startsAt))),
                _row(context, Icons.schedule_rounded, 'الوقت', '${timeRange(slot.startsAt, slot.endsAt)} (30 دقيقة)'),
                _row(context, Icons.location_on_outlined, 'التوقيت', 'بتوقيت دمشق'),
                _row(context, Icons.payments_outlined, 'السعر', Money(s.priceMinor).display, bold: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        const _PatientPicker(),
        const SizedBox(height: 12),
        _Banner(
          text: 'يمكنك إلغاء الموعد بنفسك حتى ساعتين قبل بدايته. الدفع في المركز.',
          color: cs.primary,
          icon: Icons.info_outline_rounded,
        ),
        Obx(() {
          final err = controller.submitError.value;
          if (err == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _Banner(text: err.message, color: cs.error, icon: Icons.error_outline_rounded),
          );
        }),
        const SizedBox(height: 20),
        Obx(() {
          final busy = controller.submitting.value;
          final retry =
              controller.submitError.value?.code == ErrorCode.responseUnknown ||
              controller.submitError.value?.code == ErrorCode.persistenceError;
          return FilledButton.icon(
            onPressed: busy ? null : controller.confirm,
            icon: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Icon(retry ? Icons.refresh_rounded : Icons.check_circle_rounded),
            label: Text(busy ? 'جارٍ التأكيد…' : (retry ? 'إعادة المحاولة بأمان' : 'تأكيد الحجز')),
          );
        }),
      ],
    );
  }

  Widget _row(BuildContext context, IconData icon, String label, String value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w600, fontSize: bold ? 17 : 14.5),
          ),
        ),
      ],
    ),
  );
}

class _DoneStep extends GetView<BookingFlowController> {
  const _DoneStep();

  @override
  Widget build(BuildContext context) {
    final r = controller.result.value!;
    final b = r.booking;
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 16),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.4, end: 1),
          duration: const Duration(milliseconds: 500),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Center(
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: AppColors.completed.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, size: 64, color: AppColors.completed),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'تم تأكيد موعدك!',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        Text(
          '${controller.service.value!.name} مع ${controller.doctor.value!.name}\n${dateLong(dateOf(b.startsAt))} الساعة ${timeOf(b.startsAt)}',
          textAlign: TextAlign.center,
          style: TextStyle(color: cs.onSurfaceVariant, height: 1.6),
        ),
        const SizedBox(height: 8),
        Text(
          'رقم الحجز: ${b.id}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        if (r.recovered) ...[
          const SizedBox(height: 14),
          _Banner(
            text: 'انقطع الرد أثناء الحفظ، فتحققنا من حجوزاتك ووجدنا حجزك دون تكراره.',
            color: Colors.orange.shade800,
            icon: Icons.verified_rounded,
          ),
        ],
        const SizedBox(height: 28),
        FilledButton.icon(
          onPressed: () {
            Get.until((route) => Get.currentRoute == Routes.home);
            HomeShell.goTo(HomeShell.myBookingsTab);
          },
          icon: const Icon(Icons.event_note_rounded),
          label: const Text('عرض مواعيدي'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () => Get.until((route) => Get.currentRoute == Routes.home),
          child: const Text('العودة للرئيسية'),
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({this.service, this.doctor});
  final Service? service;
  final StaffSummary? doctor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(service == null ? Icons.healing_rounded : serviceIcon(service!.id), color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              [if (service != null) service!.name, if (doctor != null) doctor!.name].join(' • '),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          if (service != null)
            Text(
              Money(service!.priceMinor).display,
              style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800),
            ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.color, required this.icon});
  final String text;
  final Color color;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(color: color, height: 1.4)),
        ),
      ],
    ),
  );
}

/// لمن الحجز: لي أو لأحد أفراد العائلة.
class _PatientPicker extends GetView<BookingFlowController> {
  const _PatientPicker();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.family_restroom_rounded, color: AppColors.gold),
                SizedBox(width: 8),
                Text('الحجز لـ', style: TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 10),
            Obx(
              () => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('أنا'),
                    selected: controller.dependentId.value == null,
                    onSelected: (_) => controller.dependentId.value = null,
                  ),
                  for (final f in controller.family)
                    ChoiceChip(
                      label: Text('${f.fullName} (${f.relation})'),
                      selected: controller.dependentId.value == f.id,
                      onSelected: (_) => controller.dependentId.value = f.id,
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: const Text('إضافة فرد'),
                    onPressed: () async {
                      final added = await showAddFamilyDialog();
                      if (added != null) {
                        await controller.loadFamily();
                        controller.dependentId.value = added.id;
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
