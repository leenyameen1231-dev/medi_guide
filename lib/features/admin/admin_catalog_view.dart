import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/money.dart';
import '../../core/specialties.dart';
import '../../data/models/models.dart';
import '../../shared/widgets.dart';
import '../auth/session_controller.dart';
import '../catalog/catalog_controller.dart';
import '../catalog/catalog_view.dart';
import 'admin_catalog_controller.dart';

class AdminCatalogView extends GetView<AdminCatalogController> {
  const AdminCatalogView({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'الخدمات والأسعار'),
              Tab(text: 'الأطباء'),
            ],
          ),
          Expanded(
            child: Obx(
              () => AsyncView<CatalogData>(
                state: controller.state.value,
                onRetry: controller.load,
                builder: (d) => TabBarView(children: [_services(context, d), _staff(context, d)]),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _services(BuildContext context, CatalogData d) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        FilledButton.tonalIcon(
          onPressed: () => _serviceDialog(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('إضافة خدمة'),
        ),
        const SizedBox(height: 12),
        for (final s in d.services) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: s.isActive ? null : Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Icon(serviceIcon(s.id)),
                ),
                title: Text(
                  s.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: s.isActive ? null : Theme.of(context).colorScheme.outline,
                  ),
                ),
                subtitle: Text(
                  '${Money(s.priceMinor, s.currencyCode).display} • ${d.staffFor(s.id).length} أطباء${s.isActive ? '' : ' • معطلة'}',
                ),
                onTap: () => _serviceDialog(s),
                trailing: Switch(
                  value: s.isActive,
                  onChanged: (v) async {
                    try {
                      await controller.setServiceActive(s, v);
                      showSuccess(v ? 'تم تفعيل الخدمة.' : 'تم تعطيل الخدمة. التاريخ محفوظ.');
                    } catch (e) {
                      showError(e);
                    }
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          'تعديل السعر لا يغيّر أسعار الحجوزات السابقة. العملة ثابتة: SYP.',
          style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _staff(BuildContext context, CatalogData d) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        FilledButton.tonalIcon(
          onPressed: () => _staffDialog(d),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('إضافة طبيب'),
        ),
        const SizedBox(height: 12),
        for (final st in d.staff) ...[
          Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () async {
                await Get.toNamed(Routes.staffDetail, arguments: st.id);
                controller.load();
              },
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Avatar(st.name, color: st.isActive ? AppColors.role(Role.staff) : Colors.grey),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(st.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            '${st.title.isEmpty ? '—' : st.title} • ${st.serviceIds.length} خدمات${st.isActive ? '' : ' • غير نشط'}',
                            style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: st.isActive,
                      onChanged: (v) async {
                        try {
                          await controller.setStaffActive(st, v);
                          showSuccess(v ? 'تم تفعيل الطبيب.' : 'تم تعطيل الطبيب.');
                        } catch (e) {
                          showError(e);
                        }
                      },
                    ),
                    const Icon(Icons.chevron_left_rounded),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Future<void> _serviceDialog([Service? s]) async {
    final name = TextEditingController(text: s?.name);
    final desc = TextEditingController(text: s?.description);
    final price = TextEditingController(text: s == null ? '' : Money.minorToInput(s.priceMinor));
    final err = RxnString();
    await Get.dialog(
      AlertDialog(
        title: Text(s == null ? 'خدمة جديدة' : 'تعديل الخدمة'),
        content: SizedBox(
          width: 400,
          child: Obx(
            () => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'اسم الخدمة'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: desc,
                  decoration: const InputDecoration(labelText: 'وصف مختصر'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'السعر', suffixText: 'ل.س'),
                ),
                if (err.value != null) ...[
                  const SizedBox(height: 10),
                  Text(err.value!, style: const TextStyle(color: AppColors.cancelled)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('تراجع')),
          BusyButton(
            label: 'حفظ',
            onPressed: () async {
              final minor = Money.parseMinor(price.text);
              if (minor == null) {
                err.value = 'أدخل سعراً صحيحاً غير سالب بمنزلتين عشريتين كحد أقصى.';
                return;
              }
              try {
                await controller.saveService(id: s?.id, name: name.text, description: desc.text, priceMinor: minor);
                Get.back();
                showSuccess('تم حفظ الخدمة.');
              } catch (e) {
                err.value = e.toString();
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _staffDialog(CatalogData d) async {
    final name = TextEditingController(text: 'د. ');
    final title = TextEditingController();
    final phone = TextEditingController();
    final password = TextEditingController();
    final specialty = 'general'.obs;
    final real = Get.find<SessionController>().usesRealAccounts;
    final selected = <String>{}.obs;
    final err = RxnString();
    await Get.dialog(
      AlertDialog(
        title: const Text('طبيب جديد'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Obx(
              () => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'الاسم الكامل'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: specialty.value,
                    decoration: const InputDecoration(labelText: 'الاختصاص'),
                    items: [for (final x in specialties) DropdownMenuItem(value: x.id, child: Text(x.name))],
                    onChanged: (v) {
                      specialty.value = v ?? 'general';
                      if (title.text.trim().isEmpty || specialties.any((x) => x.name == title.text)) {
                        title.text = specialtyById(specialty.value).name;
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'المسمى المعروض (اختياري)'),
                  ),
                  if (real) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'رقم موبايل الطبيب (للدخول)',
                        hintText: '09xxxxxxxx',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: password,
                      decoration: const InputDecoration(labelText: 'كلمة سر مبدئية (6 أحرف على الأقل)'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  const Text('الخدمات التي يقدمها:', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in d.services.where((s) => s.isActive))
                        FilterChip(
                          label: Text(s.name),
                          selected: selected.contains(s.id),
                          onSelected: (v) => v ? selected.add(s.id) : selected.remove(s.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    real
                        ? 'سيدخل الطبيب برقم موبايله وكلمة السر هذه. أضف الدوام والعيادة من صفحة الطبيب.'
                        : 'سيُنشأ حساب تجريبي بدور طبيب تلقائياً. أضف الدوام من صفحة الطبيب.',
                    style: TextStyle(fontSize: 12),
                  ),
                  if (err.value != null) Text(err.value!, style: const TextStyle(color: AppColors.cancelled)),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('تراجع')),
          BusyButton(
            label: 'إضافة',
            onPressed: () async {
              try {
                await controller.createStaff(
                  name.text,
                  title.text.trim().isEmpty ? specialtyById(specialty.value).name : title.text,
                  selected.toList(),
                  specialty: specialty.value,
                  phone: real ? phone.text : null,
                  password: real ? password.text : null,
                );
                Get.back();
                showSuccess('تمت إضافة الطبيب.');
              } catch (e) {
                err.value = e.toString();
              }
            },
          ),
        ],
      ),
    );
  }
}
