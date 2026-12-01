import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../app/theme.dart';
import '../core/errors.dart';
import '../core/format.dart';
import '../core/money.dart';
import '../data/models/models.dart';
import '../data/models/views.dart';
import 'async_state.dart';

/// يعرض Loading / Empty / Error / Data مع إعادة المحاولة (FR-23).
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.state,
    required this.builder,
    required this.onRetry,
    this.isEmpty,
    this.emptyIcon = Icons.inbox_outlined,
    this.emptyTitle = 'لا توجد بيانات',
    this.emptyMessage,
    this.emptyAction,
  });

  final AsyncState<T> state;
  final Widget Function(T data) builder;
  final VoidCallback onRetry;
  final bool Function(T data)? isEmpty;
  final IconData emptyIcon;
  final String emptyTitle;
  final String? emptyMessage;
  final Widget? emptyAction;

  @override
  Widget build(BuildContext context) {
    final data = state.data;
    if (state.status == LoadStatus.error) {
      return ErrorState(failure: state.failure!, onRetry: onRetry);
    }
    if (data == null) return const LoadingState();
    final body = (isEmpty?.call(data) ?? false)
        ? EmptyState(icon: emptyIcon, title: emptyTitle, message: emptyMessage, action: emptyAction)
        : builder(data);
    return Stack(
      children: [
        Positioned.fill(child: body),
        if (state.isLoading) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2)),
      ],
    );
  }
}

class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.message = 'جارٍ التحميل…'});
  final String message;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(message, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: cs.primaryContainer.withValues(alpha: 0.5), shape: BoxShape.circle),
              child: Icon(icon, size: 44, color: cs.primary),
            ),
            const SizedBox(height: 18),
            Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.failure, required this.onRetry});
  final AppFailure failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 56, color: cs.error),
            const SizedBox(height: 14),
            Text('حدث خطأ', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              failure.message,
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.status(status);
    final icon = switch (status) {
      BookingStatus.confirmed => Icons.event_available_rounded,
      BookingStatus.completed => Icons.task_alt_rounded,
      BookingStatus.cancelled => Icons.event_busy_rounded,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: c),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.color, this.radius = 22});
  final String name;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    final clean = name.replaceAll('د. ', '').trim();
    final letter = clean.isEmpty ? '؟' : clean.characters.first;
    return CircleAvatar(
      radius: radius,
      backgroundColor: c.withValues(alpha: 0.14),
      child: Text(
        letter,
        style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: radius * 0.8),
      ),
    );
  }
}

/// بطاقة حجز موحدة. تعرض فقط ما يتيحه BookingView لهذا الدور.
class BookingCard extends StatelessWidget {
  const BookingCard({super.key, required this.view, required this.now, this.actions = const [], this.showStaff = true});
  final BookingView view;
  final DateTime now;
  final List<Widget> actions;
  final bool showStaff;

  @override
  Widget build(BuildContext context) {
    final b = view.booking;
    final cs = Theme.of(context).colorScheme;
    final d = dateOf(b.startsAt);
    final upcoming = b.status == BookingStatus.confirmed && b.startsAt.isAfter(now);
    final c = AppColors.status(b.status);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 58,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
                  child: Column(
                    children: [
                      Text(
                        '${d.day}',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c, height: 1.1),
                      ),
                      Text(
                        monthName(d.month),
                        style: TextStyle(fontSize: 10.5, color: c),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              view.serviceName,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          StatusChip(b.status),
                        ],
                      ),
                      const SizedBox(height: 4),
                      _line(
                        context,
                        Icons.schedule_rounded,
                        '${shortDay(d.weekday)} • ${timeRange(b.startsAt, b.endsAt)}',
                      ),
                      if (showStaff) _line(context, Icons.medical_services_outlined, view.staffName),
                      if (view.customerName != null)
                        _line(
                          context,
                          Icons.person_outline_rounded,
                          view.patientName == null
                              ? view.customerName!
                              : '${view.customerName} — للمريض: ${view.patientName}',
                        ),
                      if (view.customerName == null && view.patientName != null)
                        _line(context, Icons.family_restroom_rounded, 'للمريض: ${view.patientName}'),
                      if (view.customerPhone != null) _line(context, Icons.phone_outlined, view.customerPhone!),
                      _line(context, Icons.payments_outlined, Money(b.priceAtBooking, b.currencyAtBooking).display),
                      if (upcoming)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            untilText(b.startsAt, now),
                            style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700, fontSize: 12.5),
                          ),
                        ),
                      if (b.status == BookingStatus.cancelled)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'أُلغي${view.cancelledByName != null ? ' بواسطة ${view.cancelledByName}' : ''}'
                            '${b.cancellationReason != null ? ' — ${b.cancellationReason}' : ''}',
                            style: TextStyle(color: cs.error, fontSize: 12.5),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 6, children: actions),
            ],
          ],
        ),
      ),
    );
  }

  Widget _line(BuildContext context, IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 3),
    child: Row(
      children: [
        Icon(icon, size: 15, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13.5),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ),
        ?trailing,
      ],
    ),
  );
}

// ───────────────────────── رسائل وحوارات ─────────────────────────

void showSuccess(String msg) => _snack(msg, const Color(0xFF2E7D32), Icons.check_circle_rounded);
void showError(Object e) {
  final f = AppFailure.wrap(e);
  if (f.code == ErrorCode.conflictFutureBookings) {
    showConflictDialog(f);
    return;
  }
  _snack(f.message, const Color(0xFFC62828), Icons.error_rounded);
}

void _snack(String msg, Color color, IconData icon) {
  final ctx = Get.context;
  if (ctx == null) return;
  ScaffoldMessenger.of(ctx)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: color,
        content: Row(
          children: [
            Icon(icon, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Text(msg, style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
}

/// يعرض قائمة الحجوزات المتأثرة عند رفض تغيير إداري (D-05).
Future<void> showConflictDialog(AppFailure f) {
  final items = f.affected.whereType<BookingView>().toList();
  return Get.dialog(
    AlertDialog(
      icon: const Icon(Icons.block_rounded, color: AppColors.cancelled, size: 36),
      title: const Text('تم رفض التغيير'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(f.message),
            const SizedBox(height: 8),
            const Text('الحجوزات المؤكدة المتأثرة:', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final v in items)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_rounded),
                      title: Text('${v.serviceName} — ${v.customerName ?? ''}'),
                      subtitle: Text(
                        '${dateLong(dateOf(v.booking.startsAt))} • ${timeOf(v.booking.startsAt)} • ${v.staffName}',
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'ألغِ هذه الحجوزات أو انتظر انتهاءها ثم أعد المحاولة. لا يتم أي إلغاء آلي.',
              style: TextStyle(fontSize: 12.5),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: Get.back, child: const Text('حسناً'))],
    ),
  );
}

Future<bool> confirmDialog({
  required String title,
  required String message,
  String confirm = 'تأكيد',
  bool danger = false,
}) async {
  final r = await Get.dialog<bool>(
    AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('تراجع')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.cancelled) : null,
          onPressed: () => Get.back(result: true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// حوار إدخال نص (سبب، اسم…). يعيد null عند الإلغاء.
Future<String?> textDialog({
  required String title,
  String? message,
  String label = '',
  String initial = '',
  bool required = false,
  String confirm = 'حفظ',
  bool danger = false,
}) async {
  final ctrl = TextEditingController(text: initial);
  final error = RxnString();
  final r = await Get.dialog<String>(
    AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message != null) ...[Text(message), const SizedBox(height: 12)],
          Obx(
            () => TextField(
              controller: ctrl,
              autofocus: true,
              maxLines: required ? 3 : 1,
              minLines: 1,
              decoration: InputDecoration(labelText: label, errorText: error.value),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('تراجع')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.cancelled) : null,
          onPressed: () {
            if (required && ctrl.text.trim().isEmpty) {
              error.value = 'هذا الحقل إلزامي';
              return;
            }
            Get.back(result: ctrl.text);
          },
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r;
}

/// زر يعرض مؤشر تحميل أثناء تنفيذ عملية غير متزامنة ويمنع الضغط المتكرر.
class BusyButton extends StatefulWidget {
  const BusyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.tonal = false,
    this.danger = false,
  });
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool tonal;
  final bool danger;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = _busy
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2))
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: 18), const SizedBox(width: 6)],
              Text(widget.label),
            ],
          );
    final onPressed = widget.onPressed == null || _busy ? null : _run;
    final style = widget.danger
        ? OutlinedButton.styleFrom(foregroundColor: AppColors.cancelled, minimumSize: const Size(0, 40))
        : null;
    if (widget.danger) return OutlinedButton(style: style, onPressed: onPressed, child: child);
    return widget.tonal
        ? FilledButton.tonal(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: onPressed,
            child: child,
          )
        : FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: onPressed,
            child: child,
          );
  }
}

/// زر ذهبي فاخر للإجراءات الرئيسية.
class GoldButton extends StatelessWidget {
  const GoldButton({super.key, required this.icon, required this.label, required this.onTap, this.height = 50});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double height;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.5 : 1,
    child: Material(
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(gradient: AppColors.goldGradient),
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: AppColors.navyDeep, size: 19),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    child: Text(
                      label,
                      style: const TextStyle(color: AppColors.navyDeep, fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
