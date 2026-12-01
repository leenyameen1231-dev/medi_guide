import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';
import '../../shared/widgets.dart';
import 'login_view.dart';
import 'session_controller.dart';
import 'splash_view.dart';

class AccountPickerController extends GetxController {
  AccountPickerController(this._repo);
  final AuthRepository _repo;
  final accounts = Rx<AsyncState<List<DemoAccountView>>>(const AsyncState.loading());
  final selecting = RxnString();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() => accounts.load(_repo.accounts);

  Future<void> select(String id) async {
    if (selecting.value != null) return;
    selecting.value = id;
    try {
      await Get.find<SessionController>().select(id);
    } catch (e) {
      showError(e);
    } finally {
      selecting.value = null;
    }
  }
}

/// اختيار حساب تجريبي جاهز بدل التسجيل الحقيقي (FR-01، D-06).
class AccountPickerView extends StatelessWidget {
  const AccountPickerView({super.key});

  @override
  Widget build(BuildContext context) {
    if (Get.find<SessionController>().usesRealAccounts) return const LoginView();
    final c = Get.put(AccountPickerController(Get.find()));
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Obx(
          () => AsyncView<List<DemoAccountView>>(
            state: c.accounts.value,
            onRetry: c.load,
            builder: (list) => Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
                  children: [
                    const Center(child: AppLogo(size: 68)),
                    const SizedBox(height: 14),
                    Text(
                      'أهلاً بك في Med Guide',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'نسخة تجريبية: اختر أحد الحسابات الجاهزة للدخول',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                    for (final role in Role.values) ...[
                      SectionTitle(_roleTitle(role)),
                      for (final a in list.where((a) => a.role == role)) ...[
                        _AccountTile(account: a, controller: c),
                        const SizedBox(height: 8),
                      ],
                    ],
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: Get.find<SessionController>().continueAsGuest,
                      icon: const Icon(Icons.travel_explore_rounded),
                      label: const Text('تصفح كزائر دون تسجيل'),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'تبديل الحسابات ميزة للتجربة فقط وليست مصادقة حقيقية. البيانات محفوظة على هذا الجهاز.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _roleTitle(Role r) => switch (r) {
    Role.customer => 'المراجعون',
    Role.staff => 'الأطباء',
    Role.admin => 'الإدارة',
  };
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({required this.account, required this.controller});
  final DemoAccountView account;
  final AccountPickerController controller;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.role(account.role);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => controller.select(account.accountId),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Avatar(account.name, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(account.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                    if (account.subtitle.isNotEmpty)
                      Text(
                        account.subtitle,
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  account.role.label,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              Obx(
                () => controller.selecting.value == account.accountId
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.chevron_left_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
