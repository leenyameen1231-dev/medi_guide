import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../app/theme.dart';
import '../core/center_time.dart';
import '../core/format.dart';
import '../core/money.dart';
import '../data/models/models.dart';
import '../data/models/views.dart';

/// نجوم عرض فقط.
class Stars extends StatelessWidget {
  const Stars(this.value, {super.key, this.size = 16});
  final double value;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 1; i <= 5; i++)
        Icon(
          value >= i ? Icons.star_rounded : (value >= i - 0.5 ? Icons.star_half_rounded : Icons.star_outline_rounded),
          size: size,
          color: AppColors.gold,
        ),
    ],
  );
}

/// شارة التقييم: ★ 4.8 (12) أو «جديد».
class RatingBadge extends StatelessWidget {
  const RatingBadge({super.key, required this.avg, required this.count});
  final double? avg;
  final int count;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 14, color: AppColors.gold),
          const SizedBox(width: 3),
          Text(
            avg == null ? 'جديد' : avg!.toStringAsFixed(1),
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: cs.onSurface),
          ),
          if (count > 0) Text(' ($count)', style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// حوار التقييم بعد الزيارة. يعيد (النجوم، التعليق) أو null.
Future<(int, String?)?> showRatingDialog({required String doctorName}) async {
  final rating = 0.obs;
  final comment = TextEditingController();
  const labels = {1: 'سيئ', 2: 'مقبول', 3: 'جيد', 4: 'جيد جداً', 5: 'ممتاز'};
  final ok = await Get.dialog<bool>(
    AlertDialog(
      title: const Text('كيف كانت زيارتك؟'),
      content: SizedBox(
        width: 380,
        child: Obx(
          () => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(doctorName, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      iconSize: 38,
                      onPressed: () => rating.value = i,
                      icon: Icon(
                        rating.value >= i ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: AppColors.gold,
                      ),
                    ),
                ],
              ),
              SizedBox(
                height: 22,
                child: Text(
                  labels[rating.value] ?? 'اختر عدد النجوم',
                  style: const TextStyle(color: AppColors.goldDeep, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: comment,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(hintText: 'شاركنا تجربتك (اختياري)'),
              ),
              const Text('يظهر اسمك الأول فقط مع التقييم.', style: TextStyle(fontSize: 11.5)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('لاحقاً')),
        Obx(
          () => FilledButton(
            onPressed: rating.value == 0 ? null : () => Get.back(result: true),
            child: const Text('إرسال التقييم'),
          ),
        ),
      ],
    ),
  );
  if (ok != true) return null;
  final c = comment.text.trim();
  return (rating.value, c.isEmpty ? null : c);
}

/// تذكرة الدخول الرقمية: رمز QR برقم الحجز يُبرز عند الاستقبال.
Future<void> showBookingTicket(BookingView v, {String? clinicName}) {
  final b = v.booking;
  return Get.bottomSheet(
    SafeArea(
      child: Container(
        margin: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: AppColors.heroGradient,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.confirmation_number_rounded, color: AppColors.goldLight),
                  SizedBox(width: 8),
                  Text(
                    'تذكرة الدخول',
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const GoldDivider(),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                child: QrImageView(
                  data: 'MAWIDI:${b.id}',
                  size: 190,
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: AppColors.navy),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.circle,
                    color: AppColors.navy,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                b.id,
                style: const TextStyle(color: AppColors.goldLight, fontWeight: FontWeight.w800, letterSpacing: 1.2),
                textDirection: TextDirection.ltr,
              ),
              const SizedBox(height: 14),
              _ticketRow(Icons.medical_services_outlined, '${v.serviceName} — ${v.staffName}'),
              _ticketRow(Icons.event_rounded, dateLong(dateOf(b.startsAt))),
              _ticketRow(Icons.schedule_rounded, '${timeRange(b.startsAt, b.endsAt)} بتوقيت دمشق'),
              if (clinicName != null) _ticketRow(Icons.local_hospital_outlined, clinicName),
              _ticketRow(Icons.payments_outlined, Money(b.priceAtBooking, b.currencyAtBooking).display),
              const SizedBox(height: 10),
              const Text(
                'أبرز هذه التذكرة عند الاستقبال. يُفضّل الحضور قبل الموعد بعشر دقائق.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    ),
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
  );
}

Widget _ticketRow(IconData icon, String text) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 3),
  child: Row(
    children: [
      Icon(icon, size: 17, color: AppColors.goldLight),
      const SizedBox(width: 8),
      Expanded(
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 14)),
      ),
    ],
  ),
);

/// بطاقة «موعدك القادم» الفاخرة مع عدّ تنازلي وتذكرة الدخول.
class NextAppointmentCard extends StatelessWidget {
  const NextAppointmentCard({super.key, required this.view, required this.now, this.clinicName, this.onOpenAll});
  final BookingView view;
  final DateTime now;
  final String? clinicName;
  final VoidCallback? onOpenAll;

  @override
  Widget build(BuildContext context) {
    final b = view.booking;
    final d = dateOf(b.startsAt);
    final today = dateOf(now);
    final diff = today.daysUntil(d);
    final when = diff == 0 ? 'اليوم' : (diff == 1 ? 'غداً' : '${weekdayNames[d.weekday]} ${dateShort(d)}');
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: AppColors.goldGradient,
        boxShadow: [
          BoxShadow(color: AppColors.gold.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 8)),
        ],
      ),
      padding: const EdgeInsets.all(1.6),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(gradient: AppColors.heroGradient, borderRadius: BorderRadius.circular(22.4)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.event_available_rounded, color: AppColors.goldLight, size: 20),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'موعدك القادم',
                    style: TextStyle(color: AppColors.goldLight, fontWeight: FontWeight.w800),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(untilText(b.startsAt, now), style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  timeOf(b.startsAt),
                  style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, height: 1),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      when,
                      style: const TextStyle(color: Colors.white70, fontSize: 15),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${view.staffName} • ${view.serviceName}',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            ),
            if (clinicName != null) Text(clinicName!, style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: GoldPill(
                    icon: Icons.qr_code_2_rounded,
                    label: 'تذكرة الدخول',
                    onTap: () => showBookingTicket(view, clinicName: clinicName),
                  ),
                ),
                if (onOpenAll != null) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: onOpenAll,
                    child: const Text('كل مواعيدي', style: TextStyle(color: Colors.white70)),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class GoldPill extends StatelessWidget {
  const GoldPill({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: Ink(
      decoration: const BoxDecoration(gradient: AppColors.goldGradient),
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 42,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: AppColors.navyDeep),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  child: Text(
                    label,
                    style: const TextStyle(color: AppColors.navyDeep, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

bool isUpcoming(BookingView v, DateTime now) =>
    v.booking.status == BookingStatus.confirmed && v.booking.endsAt.isAfter(now);
