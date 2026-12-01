import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../data/models/models.dart';
import '../../shared/widgets.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../auth/login_view.dart';
import '../doctors/doctor_profile_view.dart';
import '../family/family_view.dart';
import '../auth/session_controller.dart';

/// الحساب: تعديل الاسم فقط، التبديل، الخروج، إعادة الضبط (FR-02/03/27).
class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    final cs = Theme.of(context).colorScheme;
    return Obx(() {
      final info = s.session.value;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Avatar(
                    info?.profile.fullName ?? 'زائر',
                    color: info == null ? Colors.grey : AppColors.role(info.role),
                    radius: 38,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    info?.profile.fullName ?? 'زائر',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    info == null ? 'تتصفح دون حساب' : 'الدور: ${info.role.label}',
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                  if (info?.profile.phone != null)
                    Text(info!.profile.phone!, style: TextStyle(color: cs.onSurfaceVariant)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                if (info?.role == Role.customer)
                  ListTile(
                    leading: const Icon(Icons.family_restroom_rounded),
                    title: const Text('أفراد العائلة'),
                    subtitle: const Text('احجز لأطفالك ووالديك من حسابك'),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => Get.to(() => const FamilyView()),
                  ),
                if (info?.role == Role.staff && info?.staffId != null)
                  ListTile(
                    leading: const Icon(Icons.badge_rounded),
                    title: const Text('ملفي التعريفي'),
                    subtitle: const Text('النبذة والخبرة والشهادات التي يراها المرضى'),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () async {
                      final repo = Get.find<CatalogRepository>();
                      DoctorProfile? current;
                      try {
                        current = await repo.doctorProfile(info!.staffId!);
                      } catch (_) {}
                      await showDoctorProfileEditor(current: current, onSave: repo.updateMyDoctorProfile);
                    },
                  ),
                if (info != null)
                  ListTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: const Text('تعديل الاسم'),
                    subtitle: const Text('يمكن تعديل الاسم فقط'),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () async {
                      final name = await textDialog(
                        title: 'تعديل الاسم',
                        label: 'الاسم الكامل',
                        initial: info.profile.fullName,
                        required: true,
                      );
                      if (name == null) return;
                      try {
                        await s.updateName(name);
                        showSuccess('تم تحديث الاسم.');
                      } catch (e) {
                        showError(e);
                      }
                    },
                  ),
                if (info == null || !s.usesRealAccounts)
                  ListTile(
                    leading: const Icon(Icons.switch_account_outlined),
                    title: Text(info == null ? (s.usesRealAccounts ? 'تسجيل الدخول' : 'اختيار حساب') : 'تبديل الحساب'),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: s.switchAccount,
                  ),
                if (info != null)
                  ListTile(
                    leading: const Icon(Icons.logout_rounded),
                    title: const Text('تسجيل الخروج'),
                    onTap: () async {
                      try {
                        await s.signOut();
                      } catch (e) {
                        showError(e);
                      }
                    },
                  ),
              ],
            ),
          ),
          const SectionTitle('المظهر'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Obx(() {
                final t = Get.find<ThemeController>();
                return SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto_rounded),
                      label: Text('تلقائي'),
                    ),
                    ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded), label: Text('فاتح')),
                    ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded), label: Text('داكن')),
                  ],
                  selected: {t.mode.value},
                  onSelectionChanged: (s) => t.set(s.first),
                );
              }),
            ),
          ),
          const SectionTitle('الإعدادات'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.dns_outlined),
                  title: const Text('إعدادات السيرفر'),
                  subtitle: Text(s.usesRealAccounts ? 'متصل بالسيرفر المشترك' : 'البيانات على هذا الجهاز فقط'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: showServerSettings,
                ),
                ListTile(
                  leading: const Icon(Icons.bug_report_outlined),
                  title: const Text('محاكاة الأعطال'),
                  subtitle: const Text('بطء وفشل القراءة/الكتابة وفقد الرد'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => Get.toNamed(Routes.devTools),
                ),
                if (!s.usesRealAccounts)
                  ListTile(
                    leading: const Icon(Icons.restart_alt_rounded, color: AppColors.cancelled),
                    title: const Text('إعادة ضبط بيانات التجربة', style: TextStyle(color: AppColors.cancelled)),
                    subtitle: const Text('يعيد البيانات الأصلية ويمسح الجلسة'),
                    onTap: () async {
                      if (await confirmDialog(
                        title: 'إعادة ضبط التجربة؟',
                        message: 'سيتم حذف كل الحجوزات والتعديلات المحلية على هذا الجهاز واستعادة البيانات الأصلية.',
                        confirm: 'إعادة الضبط',
                        danger: true,
                      )) {
                        try {
                          await s.resetDemo();
                          showSuccess('تمت إعادة ضبط التجربة.');
                        } catch (e) {
                          showError(e);
                        }
                      }
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Med Guide — دليلك الطبي • الإصدار 1.0\n'
            '${s.usesRealAccounts ? 'متصل بالسيرفر: حجوزاتك تظهر على كل أجهزتك.' : 'وضع تجريبي: البيانات على هذا الجهاز فقط.'}\n'
            'الأوقات بتوقيت دمشق (Asia/Damascus).',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.6),
          ),
          if (info?.role == Role.admin) const SizedBox(height: 8),
        ],
      );
    });
  }
}
