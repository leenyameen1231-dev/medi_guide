import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../data/models/models.dart';
import '../../shared/widgets.dart';
import '../auth/session_controller.dart';
import '../booking/booking_flow_controller.dart';
import '../../core/clock.dart';
import '../../shared/premium.dart';
import '../doctors/doctor_widgets.dart';
import '../doctors/doctors_map_view.dart';
import '../doctors/favorites_controller.dart';
import '../home/home_shell.dart';
import '../doctors/location_controller.dart';
import 'catalog_controller.dart';

const _serviceIcons = <String, IconData>{
  'sv-general': Icons.medical_services_rounded,
  'sv-followup': Icons.replay_circle_filled_rounded,
  'sv-dental': Icons.mood_rounded,
  'sv-peds': Icons.child_care_rounded,
  'sv-derm': Icons.spa_rounded,
  'sv-ecg': Icons.monitor_heart_rounded,
};

IconData serviceIcon(String id) => _serviceIcons[id] ?? Icons.healing_rounded;

/// يبدأ الحجز أو يطلب اختيار حساب للزائر (D-08، FR-24).
void startBooking({String? serviceId, String? staffId, DateTime? startsAt}) {
  final s = Get.find<SessionController>();
  if (s.isGuest) {
    Get.dialog(
      AlertDialog(
        icon: const Icon(Icons.lock_person_rounded, size: 36),
        title: const Text('الحجز يتطلب حساباً'),
        content: const Text('اختر أحد حسابات المراجعين التجريبية لإتمام الحجز.'),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('لاحقاً')),
          FilledButton(onPressed: () => s.switchAccount(), child: const Text('اختيار حساب')),
        ],
      ),
    );
    return;
  }
  if (s.role != Role.customer) return;
  Get.toNamed(
    Routes.book,
    arguments: BookingArgs(serviceId: serviceId, staffId: staffId, startsAt: startsAt),
  );
}

class CatalogView extends GetView<CatalogController> {
  const CatalogView({super.key});

  @override
  Widget build(BuildContext context) {
    final session = Get.find<SessionController>();
    final canBook = session.isGuest || session.role == Role.customer;
    return Obx(
      () => AsyncView<CatalogData>(
        state: controller.state.value,
        onRetry: controller.load,
        isEmpty: (d) => d.services.isEmpty,
        emptyIcon: Icons.medical_services_outlined,
        emptyTitle: 'لا توجد خدمات متاحة حالياً',
        emptyMessage: 'سيضيف المركز خدماته قريباً.',
        builder: (d) => RefreshIndicator(
          onRefresh: controller.load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              _Hero(name: session.session.value?.profile.fullName, canBook: canBook),
              Obx(() {
                final next = controller.nextBooking.value;
                if (next == null) return const SizedBox(height: 14);
                final clinic = d.staff.where((s) => s.id == next.booking.staffId).firstOrNull?.clinic?.name;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: NextAppointmentCard(
                    view: next,
                    now: Get.find<Clock>().now(),
                    clinicName: clinic,
                    onOpenAll: () => HomeShell.goTo(HomeShell.myBookingsTab),
                  ),
                );
              }),
              TextField(
                onChanged: (v) => controller.query.value = v,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'ابحث عن خدمة أو طبيب…',
                ),
              ),
              Obx(() {
                final services = controller.filteredServices(d);
                final staff = controller.filteredStaff(d);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionTitle('الخدمات', trailing: Text('${services.length}')),
                    if (services.isEmpty) const Text('لا نتائج مطابقة.'),
                    LayoutBuilder(
                      builder: (context, c) {
                        final cols = c.maxWidth > 700 ? 3 : (c.maxWidth > 340 ? 2 : 1);
                        return GridView.count(
                          crossAxisCount: cols,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: cols == 1 ? 2.6 : 0.98,
                          children: [
                            for (final s in services)
                              _ServiceCard(service: s, doctors: d.staffFor(s.id).length, canBook: canBook),
                          ],
                        );
                      },
                    ),
                    SectionTitle(
                      'أطباؤنا (${staff.length})',
                      trailing: TextButton.icon(
                        onPressed: openDoctorsMap,
                        icon: const Icon(Icons.map_rounded, size: 18),
                        label: const Text('الخريطة'),
                      ),
                    ),
                    const LocationBar(),
                    const SizedBox(height: 10),
                    Obx(
                      () => Wrap(
                        spacing: 8,
                        children: [
                          FilterChip(
                            avatar: const Icon(Icons.favorite_rounded, size: 16, color: AppColors.gold),
                            label: Text('المفضلون (${Get.find<FavoritesController>().ids.length})'),
                            selected: controller.favOnly.value,
                            onSelected: (v) => controller.favOnly.value = v,
                          ),
                          FilterChip(
                            avatar: const Icon(Icons.star_rounded, size: 16, color: AppColors.gold),
                            label: const Text('الأعلى تقييماً'),
                            selected: controller.topRated.value,
                            onSelected: (v) => controller.topRated.value = v,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Obx(() {
                      final loc = Get.find<LocationController>();
                      final favs = Get.find<FavoritesController>().ids;
                      loc.location.value; // إعادة الترتيب عند تغير الموقع
                      final loaded = controller.slotsLoaded.value;
                      final top = controller.topRated.value;
                      final sorted = [...staff.where((s) => !controller.favOnly.value || favs.contains(s.id))]
                        ..sort((a, b) {
                          if (top) {
                            final r = (b.ratingAvg ?? 0).compareTo(a.ratingAvg ?? 0);
                            if (r != 0) return r;
                            final c = b.ratingCount.compareTo(a.ratingCount);
                            if (c != 0) return c;
                          }
                          final da = loc.distanceTo(a), db = loc.distanceTo(b);
                          if (da == null || db == null) return 0;
                          return da.compareTo(db);
                        });
                      if (sorted.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text(
                            'لم تضف أطباء للمفضلة بعد. اضغط على القلب في بطاقة الطبيب.',
                            textAlign: TextAlign.center,
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (final st in sorted) ...[
                            DoctorCard(
                              staff: st,
                              distanceKm: loc.distanceTo(st),
                              nextSlot: controller.nextSlots[st.id],
                              slotsLoaded: loaded,
                              services: d.servicesOf(st),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      );
                    }),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.name, required this.canBook});
  final String? name;
  final bool canBook;

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greet = hour < 12 ? 'صباح الخير' : 'مساء الخير';
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: AppColors.heroGradient,
        boxShadow: [
          BoxShadow(color: AppColors.navy.withValues(alpha: 0.35), blurRadius: 28, offset: const Offset(0, 14)),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            left: -40,
            top: -40,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.gold.withValues(alpha: 0.25), width: 1.2),
              ),
            ),
          ),
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.gold.withValues(alpha: 0.18)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.workspace_premium_rounded, color: AppColors.goldLight, size: 14),
                      SizedBox(width: 4),
                      Text(
                        'رعاية طبية مميزة',
                        style: TextStyle(color: AppColors.goldLight, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  name == null ? '$greet،' : '$greet، ${name!.split(' ').first}',
                  style: const TextStyle(color: Colors.white70, fontSize: 15),
                ),
                const SizedBox(height: 2),
                const Text(
                  'صحتك تستحق الأفضل',
                  style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, height: 1.2),
                ),
                const SizedBox(height: 8),
                const GoldDivider(),
                const SizedBox(height: 10),
                const Text(
                  'نخبة من الأطباء في دمشق — احجز خلال ثوانٍ والتأكيد فوري.',
                  style: TextStyle(color: Colors.white70, height: 1.5, fontSize: 13.5),
                ),
                if (canBook) ...[
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: GoldButton(
                          icon: Icons.calendar_month_rounded,
                          label: 'احجز موعداً',
                          onTap: () => startBooking(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                            minimumSize: const Size(0, 50),
                            backgroundColor: Colors.white.withValues(alpha: 0.06),
                          ),
                          onPressed: () => HomeShell.goTo(HomeShell.symptomsTab),
                          icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                          label: const FittedBox(child: Text('مساعد الأعراض')),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.service, required this.doctors, required this.canBook});
  final Service service;
  final int doctors;
  final bool canBook;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canBook && doctors > 0 ? () => startBooking(serviceId: service.id) : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(12)),
                child: Icon(serviceIcon(service.id), color: cs.primary),
              ),
              const SizedBox(height: 10),
              Text(
                service.name,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Expanded(
                child: Text(
                  service.description,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Money(service.priceMinor, service.currencyCode).display,
                      style: TextStyle(color: cs.primary, fontWeight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    '$doctors ${doctors == 1 ? 'طبيب' : 'أطباء'}',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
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
