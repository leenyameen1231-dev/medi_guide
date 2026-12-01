import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/center_time.dart';
import '../../core/clock.dart';
import '../../core/format.dart';
import '../../core/specialties.dart';
import '../../data/location/location_service.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';
import '../../shared/widgets.dart';
import '../auth/session_controller.dart';
import '../catalog/catalog_view.dart';
import '../../shared/premium.dart';
import 'doctor_profile_view.dart';
import 'favorites_controller.dart';
import 'location_controller.dart';

/// "غداً 10:30" أو "الخميس 3 كانون الأول 09:00".
String nextSlotText(DateTime t) {
  final today = CenterTime.instance.today(Get.find<Clock>().now());
  final d = dateOf(t);
  final diff = today.daysUntil(d);
  final day = diff == 0 ? 'اليوم' : (diff == 1 ? 'غداً' : '${weekdayNames[d.weekday]} ${dateShort(d)}');
  return '$day ${timeOf(t)}';
}

Future<void> openInMaps(ClinicLocation c) async {
  final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=${c.lat},${c.lng}');
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    showError('تعذر فتح الخرائط.');
  }
}

bool get _canBook {
  final s = Get.find<SessionController>();
  return s.isGuest || s.role == Role.customer;
}

/// بطاقة طبيب: الاختصاص، العيادة، المسافة، وأقرب موعد متاح.
class DoctorCard extends StatelessWidget {
  const DoctorCard({
    super.key,
    required this.staff,
    this.distanceKm,
    this.nextSlot,
    this.slotsLoaded = true,
    this.badge,
    this.note,
    this.services = const [],
  });
  final StaffSummary staff;
  final double? distanceKm;
  final DateTime? nextSlot;
  final bool slotsLoaded;
  final String? badge;
  final String? note;
  final List<Service> services;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sp = specialtyById(staff.specialty);
    final clinic = staff.clinic;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openDoctorProfile(staff),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Avatar(staff.name, color: AppColors.role(Role.staff), radius: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                staff.name,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                              ),
                            ),
                            if (badge != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                decoration: BoxDecoration(
                                  gradient: AppColors.goldGradient,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  badge!,
                                  style: const TextStyle(
                                    color: AppColors.navyDeep,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            FavoriteButton(staffId: staff.id),
                          ],
                        ),
                        Row(
                          children: [
                            Icon(sp.icon, size: 14, color: cs.primary),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                staff.title.isEmpty ? sp.name : staff.title,
                                style: TextStyle(color: cs.primary, fontSize: 13, fontWeight: FontWeight.w600),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            RatingBadge(avg: staff.ratingAvg, count: staff.ratingCount),
                          ],
                        ),
                        if (clinic != null) ...[
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(Icons.place_outlined, size: 14, color: cs.onSurfaceVariant),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  clinic.address,
                                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (distanceKm != null)
                                Text(
                                  distanceText(distanceKm!),
                                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: cs.onSurface),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (note != null && note!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(note!, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
              ],
              if (services.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final s in services)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: cs.secondaryContainer.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(s.name, style: const TextStyle(fontSize: 11.5)),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.event_available_rounded,
                    size: 18,
                    color: nextSlot == null ? cs.outline : AppColors.completed,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      !slotsLoaded
                          ? 'جارٍ البحث عن المواعيد…'
                          : nextSlot == null
                          ? 'لا مواعيد متاحة خلال 30 يوماً'
                          : 'أقرب موعد: ${nextSlotText(nextSlot!)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: nextSlot == null ? cs.outline : null,
                      ),
                    ),
                  ),
                  if (_canBook && nextSlot != null)
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: () => startBooking(staffId: staff.id, startsAt: nextSlot),
                      child: const Text('احجز'),
                    ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => showDoctorSheet(staff),
                    child: const Text('المواعيد'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// صفحة سفلية: بيانات الطبيب وموقعه وكل مواعيده المتاحة خلال الأفق.
Future<void> showDoctorSheet(StaffSummary staff) {
  final state = Rx<AsyncState<List<DaySlots>>>(const AsyncState.loading());
  final selectedDay = 0.obs;
  Future<void> load() => state.load(() async {
    final all = await Get.find<BookingRepository>().staffAvailability(staff.id);
    return all.where((d) => d.slots.isNotEmpty).toList();
  });
  load();

  return Get.bottomSheet(
    _DoctorSheet(staff: staff, state: state, selectedDay: selectedDay, reload: load),
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
  );
}

class _DoctorSheet extends StatelessWidget {
  const _DoctorSheet({required this.staff, required this.state, required this.selectedDay, required this.reload});
  final StaffSummary staff;
  final Rx<AsyncState<List<DaySlots>>> state;
  final RxInt selectedDay;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final loc = Get.find<LocationController>();
    final clinic = staff.clinic;
    final sp = specialtyById(staff.specialty);
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: cs.outlineVariant, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: Row(
                children: [
                  Avatar(staff.name, color: AppColors.role(Role.staff), radius: 30),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(staff.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                        Text(staff.title.isEmpty ? sp.name : staff.title, style: TextStyle(color: cs.primary)),
                        const SizedBox(height: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => showReviewsSheet(staff),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              RatingBadge(avg: staff.ratingAvg, count: staff.ratingCount),
                              const SizedBox(width: 6),
                              Text(
                                staff.ratingCount == 0 ? 'لا تقييمات بعد' : 'عرض التقييمات',
                                style: TextStyle(fontSize: 12.5, color: cs.primary, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  FavoriteButton(staffId: staff.id, size: 26),
                ],
              ),
            ),
            if (clinic != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.local_hospital_rounded, color: cs.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(clinic.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(clinic.address, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                            Obx(() {
                              final d = loc.distanceTo(staff);
                              return d == null
                                  ? const SizedBox.shrink()
                                  : Text(
                                      'يبعد عنك ${distanceText(d)}',
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                    );
                            }),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => openInMaps(clinic),
                        icon: const Icon(Icons.map_rounded),
                        label: const Text('الخريطة'),
                      ),
                    ],
                  ),
                ),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: Text('المواعيد المتاحة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            Flexible(
              child: Obx(() {
                final s = state.value;
                if (s.status == LoadStatus.error) {
                  return SizedBox(
                    height: 220,
                    child: ErrorState(failure: s.failure!, onRetry: reload),
                  );
                }
                final days = s.data;
                if (days == null) return const SizedBox(height: 200, child: LoadingState());
                if (days.isEmpty) {
                  return const SizedBox(
                    height: 200,
                    child: EmptyState(icon: Icons.event_busy_rounded, title: 'لا مواعيد متاحة خلال 30 يوماً'),
                  );
                }
                final i = selectedDay.value.clamp(0, days.length - 1);
                final day = days[i];
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 70,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        scrollDirection: Axis.horizontal,
                        itemCount: days.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, k) {
                          final d = days[k];
                          final sel = k == i;
                          return ChoiceChip(
                            selected: sel,
                            onSelected: (_) => selectedDay.value = k,
                            label: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${shortDay(d.date.weekday)} ${d.date.day}/${d.date.month}',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text('${d.slots.length} موعد', style: const TextStyle(fontSize: 11)),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(dateLong(day.date), style: TextStyle(color: cs.onSurfaceVariant)),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final slot in day.slots)
                                  ActionChip(
                                    avatar: const Icon(Icons.schedule_rounded, size: 16),
                                    label: Text(timeOf(slot.startsAt)),
                                    onPressed: _canBook
                                        ? () {
                                            Get.back();
                                            startBooking(staffId: staff.id, startsAt: slot.startsAt);
                                          }
                                        : null,
                                  ),
                              ],
                            ),
                            if (_canBook) ...[
                              const SizedBox(height: 12),
                              Text(
                                'اضغط على أي وقت لحجزه.',
                                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

/// تقييمات المراجعين لطبيب — بعد زيارات مكتملة فقط.
Future<void> showReviewsSheet(StaffSummary staff) {
  final state = Rx<AsyncState<List<Review>>>(const AsyncState.loading());
  Future<void> load() => state.load(() => Get.find<BookingRepository>().staffReviews(staff.id));
  load();
  return Get.bottomSheet(
    Builder(
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        return Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'تقييمات ${staff.name}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'من مراجعين أكملوا زياراتهم فعلاً',
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      if (staff.ratingAvg != null)
                        Column(
                          children: [
                            Text(
                              staff.ratingAvg!.toStringAsFixed(1),
                              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.gold),
                            ),
                            Stars(staff.ratingAvg!, size: 14),
                          ],
                        ),
                    ],
                  ),
                ),
                const Divider(),
                Flexible(
                  child: Obx(
                    () => AsyncView<List<Review>>(
                      state: state.value,
                      onRetry: load,
                      isEmpty: (l) => l.isEmpty,
                      emptyIcon: Icons.reviews_outlined,
                      emptyTitle: 'لا تقييمات بعد',
                      emptyMessage: 'يظهر التقييم بعد أن يُكمل المراجعون زياراتهم.',
                      builder: (list) => ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const Divider(height: 22),
                        itemBuilder: (_, i) {
                          final r = list[i];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(r.customerName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  const SizedBox(width: 8),
                                  Stars(r.rating.toDouble(), size: 14),
                                  const Spacer(),
                                  Text(
                                    dateShort(dateOf(r.createdAt)),
                                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                                  ),
                                ],
                              ),
                              if (r.comment != null) ...[
                                const SizedBox(height: 4),
                                Text(r.comment!, style: TextStyle(color: cs.onSurfaceVariant, height: 1.5)),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
  );
}
