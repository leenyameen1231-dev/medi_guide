import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';
import '../../shared/widgets.dart';

const relations = ['ابن', 'ابنة', 'زوج', 'زوجة', 'أب', 'أم', 'أخ', 'أخت', 'قريب'];

/// حوار إضافة فرد من العائلة. يعيد الفرد المضاف أو null.
Future<FamilyMember?> showAddFamilyDialog() async {
  final name = TextEditingController();
  final year = TextEditingController();
  final relation = RxnString();
  final err = RxnString();
  final busy = false.obs;
  return Get.dialog<FamilyMember>(
    AlertDialog(
      title: const Text('إضافة فرد من العائلة'),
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
                const SizedBox(height: 12),
                const Text('صلة القرابة', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final r in relations)
                      ChoiceChip(label: Text(r), selected: relation.value == r, onSelected: (_) => relation.value = r),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: year,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'سنة الميلاد (اختياري)', hintText: 'مثلاً 2018'),
                ),
                if (err.value != null) ...[
                  const SizedBox(height: 10),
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
                    if (name.text.trim().length < 2) {
                      err.value = 'اكتب الاسم الكامل.';
                      return;
                    }
                    if (relation.value == null) {
                      err.value = 'اختر صلة القرابة.';
                      return;
                    }
                    final y = year.text.trim().isEmpty ? null : int.tryParse(year.text.trim());
                    if (year.text.trim().isNotEmpty && y == null) {
                      err.value = 'سنة الميلاد غير صحيحة.';
                      return;
                    }
                    busy.value = true;
                    try {
                      final m = await Get.find<BookingRepository>().addFamilyMember(
                        name.text.trim(),
                        relation.value!,
                        y,
                      );
                      Get.back(result: m);
                    } catch (e) {
                      err.value = e.toString();
                    } finally {
                      busy.value = false;
                    }
                  },
            child: const Text('إضافة'),
          ),
        ),
      ],
    ),
  );
}

/// إدارة أفراد العائلة: الحجز لهم باسمهم من حساب واحد.
class FamilyView extends StatefulWidget {
  const FamilyView({super.key});
  @override
  State<FamilyView> createState() => _FamilyViewState();
}

class _FamilyViewState extends State<FamilyView> {
  final state = Rx<AsyncState<List<FamilyMember>>>(const AsyncState.loading());
  final repo = Get.find<BookingRepository>();

  Future<void> load() => state.load(repo.family);

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) {
    final year = DateTime.now().year;
    return Scaffold(
      appBar: AppBar(title: const Text('أفراد العائلة')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.navyDeep,
        onPressed: () async {
          if (await showAddFamilyDialog() != null) await load();
        },
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('إضافة فرد'),
      ),
      body: Obx(
        () => AsyncView<List<FamilyMember>>(
          state: state.value,
          onRetry: load,
          isEmpty: (l) => l.isEmpty,
          emptyIcon: Icons.family_restroom_rounded,
          emptyTitle: 'لم تضف أحداً بعد',
          emptyMessage: 'أضف أطفالك أو والديك لتحجز لهم المواعيد من حسابك، ويظهر اسم المريض للطبيب.',
          builder: (list) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            children: [
              for (final f in list)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Avatar(f.fullName, color: AppColors.navyMid),
                    title: Text(f.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([f.relation, if (f.birthYear != null) '${year - f.birthYear!} سنة'].join(' • ')),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        if (!await confirmDialog(
                          title: 'حذف ${f.fullName}؟',
                          message: 'لن تتأثر الحجوزات السابقة.',
                          confirm: 'حذف',
                          danger: true,
                        )) {
                          return;
                        }
                        try {
                          await repo.removeFamilyMember(f.id);
                          await load();
                        } catch (e) {
                          showError(e);
                        }
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
