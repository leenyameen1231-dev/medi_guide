import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/widgets.dart';
import '../catalog/catalog_view.dart';

/// محرر ملاحظات الزيارة للطبيب المخصص. يعيد true عند الحفظ.
Future<bool> showVisitNoteEditor(BookingView v) async {
  final repo = Get.find<BookingRepository>();
  VisitNote? existing;
  try {
    existing = await repo.visitNote(v.id);
  } catch (e) {
    showError(e);
    return false;
  }
  final diagnosis = TextEditingController(text: existing?.diagnosis);
  final prescription = TextEditingController(text: existing?.prescription);
  final advice = TextEditingController(text: existing?.advice);
  final follow = RxnInt(existing?.followUpDays);
  final err = RxnString();
  final busy = false.obs;
  final patient = v.patientName ?? v.customerName ?? 'المراجع';

  final ok = await Get.dialog<bool>(
    AlertDialog(
      title: const Text('ملاحظات الزيارة'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Obx(
            () => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('$patient • ${v.serviceName} • ${dateShort(dateOf(v.booking.startsAt))}'),
                const SizedBox(height: 14),
                TextField(
                  controller: diagnosis,
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(labelText: 'التشخيص', prefixIcon: Icon(Icons.biotech_outlined)),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: prescription,
                  maxLines: 4,
                  minLines: 1,
                  decoration: const InputDecoration(
                    labelText: 'الوصفة / العلاج',
                    prefixIcon: Icon(Icons.medication_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: advice,
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(
                    labelText: 'توصيات للمريض',
                    prefixIcon: Icon(Icons.tips_and_updates_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('موعد المراجعة المقترح', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final d in const [null, 3, 7, 14, 30, 90])
                      ChoiceChip(
                        label: Text(d == null ? 'لا يلزم' : 'بعد $d يوماً'),
                        selected: follow.value == d,
                        onSelected: (_) => follow.value = d,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('تظهر هذه الملاحظات للمريض فقط، ولا تظهر لإدارة المركز.', style: TextStyle(fontSize: 12)),
                if (err.value != null) ...[
                  const SizedBox(height: 8),
                  Text(err.value!, style: const TextStyle(color: AppColors.cancelled)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('تراجع')),
        Obx(
          () => FilledButton(
            onPressed: busy.value
                ? null
                : () async {
                    String? t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
                    busy.value = true;
                    try {
                      await repo.saveVisitNote(
                        v.id,
                        VisitNote(
                          diagnosis: t(diagnosis),
                          prescription: t(prescription),
                          advice: t(advice),
                          followUpDays: follow.value,
                        ),
                      );
                      Get.back(result: true);
                    } catch (e) {
                      err.value = e.toString();
                    } finally {
                      busy.value = false;
                    }
                  },
            child: const Text('حفظ'),
          ),
        ),
      ],
    ),
  );
  if (ok == true) showSuccess('تم حفظ ملاحظات الزيارة، وأُبلغ المريض.');
  return ok == true;
}

/// عرض ملاحظات الطبيب للمريض.
Future<void> showVisitNoteSheet(BookingView v) async {
  VisitNote? note;
  try {
    note = await Get.find<BookingRepository>().visitNote(v.id);
  } catch (e) {
    showError(e);
    return;
  }
  if (note == null || note.isEmpty) {
    showError('لا توجد ملاحظات لهذه الزيارة بعد.');
    return;
  }
  final n = note;
  await Get.bottomSheet(
    Builder(
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        Widget section(IconData icon, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: AppColors.goldDeep),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(body, style: const TextStyle(height: 1.5)),
                  ],
                ),
              ),
            ],
          ),
        );
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.description_rounded, color: AppColors.gold),
                      SizedBox(width: 8),
                      Text('ملاحظات الطبيب', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${v.staffName} • ${v.serviceName} • ${dateLong(dateOf(v.booking.startsAt))}'
                    '${v.patientName != null ? ' • للمريض ${v.patientName}' : ''}',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                  ),
                  const Divider(height: 28),
                  if (n.diagnosis != null) section(Icons.biotech_outlined, 'التشخيص', n.diagnosis!),
                  if (n.prescription != null) section(Icons.medication_outlined, 'الوصفة / العلاج', n.prescription!),
                  if (n.advice != null) section(Icons.tips_and_updates_outlined, 'التوصيات', n.advice!),
                  if (n.followUpDays != null) ...[
                    section(
                      Icons.event_repeat_rounded,
                      'موعد المراجعة',
                      'ينصح الطبيب بمراجعة بعد ${n.followUpDays} يوماً '
                          '(حوالي ${dateLong(dateOf(v.booking.startsAt.add(Duration(days: n.followUpDays!))))}).',
                    ),
                    GoldButton(
                      icon: Icons.calendar_month_rounded,
                      label: 'احجز موعد المراجعة',
                      onTap: () {
                        Get.back();
                        startBooking(staffId: v.booking.staffId);
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'هذه الملاحظات للاطلاع، ولا تغني عن استشارة طبيبك عند تغير الأعراض.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
  );
}
