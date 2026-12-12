import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../chat/chat_views.dart';
import '../../app/theme.dart';
import '../../core/center_time.dart';
import '../../core/format.dart';
import '../../core/specialties.dart';
import '../../data/location/location_service.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../auth/session_controller.dart';
import 'doctor_widgets.dart';
import 'favorites_controller.dart';
import 'location_controller.dart';

void openDoctorProfile(StaffSummary staff) => Get.to(() => DoctorProfileView(staff: staff));

/// صفحة الطبيب الكاملة: نبذة وخبرة وتعليم ولغات ودوام وتقييمات، مع الحجز.
class DoctorProfileView extends StatefulWidget {
  const DoctorProfileView({super.key, required this.staff});
  final StaffSummary staff;
  @override
  State<DoctorProfileView> createState() => _DoctorProfileViewState();
}

class _DoctorProfileViewState extends State<DoctorProfileView> {
  final state = Rx<AsyncState<DoctorProfile>>(const AsyncState.loading());
  Future<void> load() => state.load(() => Get.find<CatalogRepository>().doctorProfile(widget.staff.id));

  bool get canBook {
    final s = Get.find<SessionController>();
    return s.isGuest || s.role == Role.customer;
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Obx(() => AsyncView<DoctorProfile>(state: state.value, onRetry: load, builder: (p) => _body(context, p))),
      bottomNavigationBar: canBook
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: GoldButton(
                        icon: Icons.calendar_month_rounded,
                        label: 'احجز موعداً مع ${widget.staff.name}',
                        height: 54,
                        onTap: () => showDoctorSheet(widget.staff),
                      ),
                    ),
                    if (Get.find<SessionController>().role == Role.customer) ...[
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 54,
                        height: 54,
                        child: IconButton.filledTonal(
                          tooltip: 'مراسلة الطبيب',
                          onPressed: () => openChatWithDoctor(widget.staff.id),
                          icon: const Icon(Icons.forum_rounded),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _body(BuildContext context, DoctorProfile p) {
    final cs = Theme.of(context).colorScheme;
    final st = p.staff;
    final sp = specialtyById(st.specialty);
    final loc = Get.find<LocationController>();
    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 270,
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          actions: [FavoriteButton(staffId: st.id, size: 26)],
          flexibleSpace: FlexibleSpaceBar(
            background: Container(
              decoration: const BoxDecoration(gradient: AppColors.heroGradient),
              child: SafeArea(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.goldGradient),
                      child: CircleAvatar(
                        radius: 46,
                        backgroundColor: AppColors.navyMid,
                        child: Text(
                          st.name.replaceAll('د. ', '').characters.first,
                          style: const TextStyle(color: AppColors.goldLight, fontSize: 38, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      st.name,
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(sp.icon, color: AppColors.goldLight, size: 16),
                        const SizedBox(width: 4),
                        Text(st.title.isEmpty ? sp.name : st.title, style: const TextStyle(color: AppColors.goldLight)),
                      ],
                    ),
                    const SizedBox(height: 18),
                  ],
                ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          sliver: SliverList.list(
            children: [
              Row(
                children: [
                  _Stat(
                    icon: Icons.star_rounded,
                    value: st.ratingAvg?.toStringAsFixed(1) ?? 'جديد',
                    label: '${st.ratingCount} تقييم',
                  ),
                  const SizedBox(width: 8),
                  _Stat(
                    icon: Icons.workspace_premium_rounded,
                    value: p.experienceYears == null ? '—' : '${p.experienceYears}',
                    label: 'سنة خبرة',
                  ),
                  const SizedBox(width: 8),
                  _Stat(icon: Icons.groups_rounded, value: '${p.patientsCount}', label: 'مريض عبر التطبيق'),
                ],
              ),
              if (p.bio != null) ...[
                const SectionTitle('نبذة'),
                Text(p.bio!, style: const TextStyle(height: 1.7, fontSize: 15)),
              ],
              if (p.education != null) ...[
                const SectionTitle('التعليم والشهادات'),
                for (final line in p.education!.split('\n').where((l) => l.trim().isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        const Icon(Icons.school_rounded, size: 18, color: AppColors.gold),
                        const SizedBox(width: 8),
                        Expanded(child: Text(line.trim())),
                      ],
                    ),
                  ),
              ],
              if (p.languages != null) ...[
                const SectionTitle('اللغات'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final l in p.languages!.split(RegExp('[،,]')).map((e) => e.trim()).where((e) => e.isNotEmpty))
                      Chip(avatar: const Icon(Icons.translate_rounded, size: 16), label: Text(l)),
                  ],
                ),
              ],
              if (st.clinic != null) ...[
                const SectionTitle('العيادة'),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.local_hospital_rounded, color: AppColors.gold),
                    title: Text(st.clinic!.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Obx(() {
                      final d = loc.distanceTo(st);
                      return Text([st.clinic!.address, if (d != null) 'يبعد عنك ${distanceText(d)}'].join('\n'));
                    }),
                    trailing: TextButton.icon(
                      onPressed: () => openInMaps(st.clinic!),
                      icon: const Icon(Icons.map_rounded),
                      label: const Text('الخريطة'),
                    ),
                  ),
                ),
              ],
              const SectionTitle('أوقات الدوام'),
              _WeeklyHours(hours: p.hours),
              SectionTitle(
                'آراء المرضى',
                trailing: st.ratingCount > 3
                    ? TextButton(onPressed: () => showReviewsSheet(st), child: const Text('عرض الكل'))
                    : null,
              ),
              if (p.reviews.isEmpty)
                Text('لا تقييمات بعد. يقيّم المرضى بعد اكتمال زياراتهم.', style: TextStyle(color: cs.onSurfaceVariant))
              else
                for (final r in p.reviews)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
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
                          if (r.comment != null) ...[const SizedBox(height: 4), Text(r.comment!)],
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value, required this.label});
  final IconData icon;
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: Column(
          children: [
            Icon(icon, color: AppColors.gold),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    ),
  );
}

class _WeeklyHours extends StatelessWidget {
  const _WeeklyHours({required this.hours});
  final List<WorkingHours> hours;
  static const order = [7, 1, 2, 3, 4, 5, 6];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            for (final d in order)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                child: Row(
                  children: [
                    SizedBox(
                      width: 90,
                      child: Text(weekdayNames[d]!, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Expanded(
                      child: Builder(
                        builder: (_) {
                          final ps = hours.where((h) => h.weekday == d).toList();
                          return Text(
                            ps.isEmpty
                                ? 'عطلة'
                                : ps
                                      .map((h) => '${formatMinute(h.startMinute)} – ${formatMinute(h.endMinute)}')
                                      .join('   ،   '),
                            textAlign: TextAlign.end,
                            style: TextStyle(color: ps.isEmpty ? cs.outline : null),
                          );
                        },
                      ),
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

/// محرر الملف التعريفي للطبيب (للمدير أو للطبيب نفسه).
Future<void> showDoctorProfileEditor({
  required DoctorProfile? current,
  required Future<void> Function(DoctorProfileInput input) onSave,
}) async {
  final bio = TextEditingController(text: current?.bio);
  final years = TextEditingController(text: current?.experienceYears?.toString());
  final langs = TextEditingController(text: current?.languages);
  final edu = TextEditingController(text: current?.education);
  final err = RxnString();
  final busy = false.obs;
  await Get.dialog(
    AlertDialog(
      title: const Text('الملف التعريفي للطبيب'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Obx(
            () => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: bio,
                  maxLines: 5,
                  minLines: 2,
                  maxLength: 1000,
                  decoration: const InputDecoration(labelText: 'نبذة يراها المرضى'),
                ),
                TextField(
                  controller: years,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'سنوات الخبرة'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: langs,
                  decoration: const InputDecoration(labelText: 'اللغات', hintText: 'العربية، الإنكليزية'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: edu,
                  maxLines: 4,
                  minLines: 2,
                  decoration: const InputDecoration(labelText: 'التعليم والشهادات (سطر لكل شهادة)'),
                ),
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
        TextButton(onPressed: () => Get.back(), child: const Text('تراجع')),
        Obx(
          () => FilledButton(
            onPressed: busy.value
                ? null
                : () async {
                    final y = years.text.trim().isEmpty ? null : int.tryParse(years.text.trim());
                    if (years.text.trim().isNotEmpty && y == null) {
                      err.value = 'سنوات الخبرة رقم.';
                      return;
                    }
                    String? t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
                    busy.value = true;
                    try {
                      await onSave(
                        DoctorProfileInput(bio: t(bio), experienceYears: y, languages: t(langs), education: t(edu)),
                      );
                      Get.back();
                      showSuccess('تم حفظ الملف التعريفي.');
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
}
