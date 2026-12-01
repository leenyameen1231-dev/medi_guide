import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../core/center_time.dart';
import '../../core/clock.dart';
import '../../core/format.dart';
import '../../core/specialties.dart';
import '../../data/models/views.dart';
import '../../data/models/models.dart';
import '../../shared/widgets.dart';
import '../../data/repositories.dart';
import '../doctors/doctor_profile_view.dart';
import 'staff_detail_controller.dart';

class StaffDetailView extends GetView<StaffDetailController> {
  const StaffDetailView({super.key});

  /// ترتيب الأسبوع كما في سوريا: الأحد أولاً.
  static const weekOrder = [7, 1, 2, 3, 4, 5, 6];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Obx(() => Text(controller.state.value.data?.schedule.staff.name ?? 'الطبيب')),
        actions: [
          Obx(() {
            final st = controller.state.value.data?.schedule.staff;
            if (st == null) return const SizedBox.shrink();
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'الملف التعريفي (نبذة، خبرة، شهادات)',
                  icon: const Icon(Icons.badge_rounded),
                  onPressed: () async {
                    DoctorProfile? current;
                    try {
                      current = await Get.find<CatalogRepository>().doctorProfile(st.id);
                    } catch (_) {}
                    await showDoctorProfileEditor(
                      current: current,
                      onSave: (input) => Get.find<AdminRepository>().updateDoctorProfile(st.id, input),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'تعديل البيانات',
                  icon: const Icon(Icons.edit_rounded),
                  onPressed: () => _editInfo(st),
                ),
              ],
            );
          }),
        ],
      ),
      body: Obx(
        () => AsyncView<StaffDetailData>(
          state: controller.state.value,
          onRetry: controller.load,
          builder: (d) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: RefreshIndicator(
                onRefresh: controller.load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 60),
                  children: [
                    _header(context, d),
                    const SectionTitle('الخدمات المرتبطة'),
                    _services(d),
                    SectionTitle(
                      'الدوام الأسبوعي',
                      trailing: Text(
                        'بتوقيت دمشق',
                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                    _hours(context, d),
                    SectionTitle(
                      'الإجازات والغياب',
                      trailing: TextButton.icon(
                        onPressed: _addTimeOff,
                        icon: const Icon(Icons.add),
                        label: const Text('إضافة'),
                      ),
                    ),
                    _timeOff(context, d),
                    const SizedBox(height: 12),
                    Text(
                      'أي تغيير يمس حجزاً مؤكداً قادماً يُرفض كاملاً مع عرض الحجوزات المتأثرة. لا إلغاء أو إعادة جدولة آلية.',
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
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

  Widget _header(BuildContext context, StaffDetailData d) {
    final st = d.schedule.staff;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Avatar(st.name, color: AppColors.role(Role.staff), radius: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(st.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  Text(
                    st.title.isEmpty ? '—' : st.title,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Chip(
              label: Text(st.isActive ? 'نشط' : 'غير نشط'),
              backgroundColor: (st.isActive ? AppColors.completed : Colors.grey).withValues(alpha: 0.12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _services(StaffDetailData d) {
    final linked = d.schedule.staff.serviceIds.toSet();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final s in d.services)
          FilterChip(
            label: Text('${s.name}${s.isActive ? '' : ' (معطلة)'}'),
            selected: linked.contains(s.id),
            onSelected: (v) => _run(() => controller.setLinked(s.id, v), v ? 'تم ربط الخدمة.' : 'تم فك الربط.'),
          ),
      ],
    );
  }

  Widget _hours(BuildContext context, StaffDetailData d) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Column(
        children: [
          for (final day in weekOrder) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 78,
                    child: Text(weekdayNames[day]!, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final periods = d.schedule.hours.where((h) => h.weekday == day).toList();
                        if (periods.isEmpty) return Text('عطلة', style: TextStyle(color: cs.outline));
                        return Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final h in periods)
                              InputChip(
                                label: Text('${formatMinute(h.startMinute)} – ${formatMinute(h.endMinute)}'),
                                onPressed: () => _editPeriod(day, h),
                                onDeleted: () async {
                                  if (await confirmDialog(
                                    title: 'حذف فترة دوام',
                                    message:
                                        '${weekdayNames[day]} ${formatMinute(h.startMinute)} – ${formatMinute(h.endMinute)}',
                                    confirm: 'حذف',
                                    danger: true,
                                  )) {
                                    await _run(() => controller.deleteHours(h), 'تم حذف الفترة.');
                                  }
                                },
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: 'إضافة فترة',
                    onPressed: () => _editPeriod(day, null),
                    icon: const Icon(Icons.add_circle_outline_rounded),
                  ),
                ],
              ),
            ),
            if (day != weekOrder.last) const Divider(height: 1),
          ],
        ],
      ),
    );
  }

  Widget _timeOff(BuildContext context, StaffDetailData d) {
    final now = Get.find<Clock>().now();
    final list = d.schedule.timeOff;
    if (list.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Text('لا إجازات مسجلة.', textAlign: TextAlign.center),
        ),
      );
    }
    return Column(
      children: [
        for (final t in list)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(Icons.beach_access_rounded, color: t.endsAt.isBefore(now) ? Colors.grey : Colors.orange),
              title: Text(
                '${dateShort(dateOf(t.startsAt))} ${timeOf(t.startsAt)}  ←  ${dateShort(dateOf(t.endsAt))} ${timeOf(t.endsAt)}',
              ),
              subtitle: Text(t.reason ?? 'دون سبب', style: const TextStyle(fontSize: 12.5)),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () async {
                  if (await confirmDialog(
                    title: 'حذف الإجازة',
                    message: 'ستعود الخانات متاحة للحجز.',
                    confirm: 'حذف',
                    danger: true,
                  )) {
                    await _run(() => controller.deleteTimeOff(t), 'تم حذف الإجازة.');
                  }
                },
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _run(Future<void> Function() op, String ok) async {
    try {
      await op();
      showSuccess(ok);
    } catch (e) {
      showError(e);
    }
  }

  Future<void> _editInfo(StaffSummary st) async {
    final n = TextEditingController(text: st.name);
    final t = TextEditingController(text: st.title);
    final cName = TextEditingController(text: st.clinic?.name ?? '');
    final cAddr = TextEditingController(text: st.clinic?.address ?? '');
    final lat = TextEditingController(text: st.clinic?.lat.toString() ?? '');
    final lng = TextEditingController(text: st.clinic?.lng.toString() ?? '');
    final spec = st.specialty.obs;
    final err = RxnString();
    final ok = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('بيانات الطبيب والعيادة'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Obx(
              () => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: n,
                    decoration: const InputDecoration(labelText: 'الاسم'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: specialties.any((x) => x.id == spec.value) ? spec.value : 'general',
                    decoration: const InputDecoration(labelText: 'الاختصاص (لترشيحات الأعراض)'),
                    items: [for (final x in specialties) DropdownMenuItem(value: x.id, child: Text(x.name))],
                    onChanged: (v) => spec.value = v ?? 'general',
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: t,
                    decoration: const InputDecoration(labelText: 'المسمى المعروض'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: cName,
                    decoration: const InputDecoration(labelText: 'اسم العيادة'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: cAddr,
                    decoration: const InputDecoration(labelText: 'العنوان'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: lat,
                          textDirection: TextDirection.ltr,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          decoration: const InputDecoration(labelText: 'خط العرض'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: lng,
                          textDirection: TextDirection.ltr,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          decoration: const InputDecoration(labelText: 'خط الطول'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'انسخ الإحداثيات من خرائط Google (ضغطة مطولة على موقع العيادة).',
                    style: TextStyle(fontSize: 12),
                  ),
                  if (err.value != null) Text(err.value!, style: const TextStyle(color: AppColors.cancelled)),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: const Text('تراجع')),
          FilledButton(
            onPressed: () {
              final hasAny = [cName, cAddr, lat, lng].any((c) => c.text.trim().isNotEmpty);
              if (hasAny &&
                  (cName.text.trim().isEmpty ||
                      cAddr.text.trim().isEmpty ||
                      double.tryParse(lat.text.trim()) == null ||
                      double.tryParse(lng.text.trim()) == null)) {
                err.value = 'أكمل اسم العيادة والعنوان والإحداثيات بأرقام صحيحة.';
                return;
              }
              Get.back(result: true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final la = double.tryParse(lat.text.trim()), lo = double.tryParse(lng.text.trim());
    final clinic = la == null || lo == null
        ? null
        : ClinicLocation(name: cName.text.trim(), address: cAddr.text.trim(), lat: la, lng: lo);
    await _run(() => controller.updateInfo(n.text, t.text, spec.value, clinic), 'تم الحفظ.');
  }

  Future<void> _editPeriod(int day, WorkingHours? h) async {
    final ctx = Get.context!;
    final start = (h?.startMinute ?? 9 * 60).obs;
    final end = (h?.endMinute ?? 13 * 60).obs;

    Future<void> pick(RxInt target) async {
      final t = await showTimePicker(
        context: ctx,
        initialTime: TimeOfDay(hour: target.value ~/ 60 % 24, minute: target.value % 60),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
      );
      if (t != null) target.value = t.hour * 60 + t.minute;
    }

    final ok = await Get.dialog<bool>(
      AlertDialog(
        title: Text('${h == null ? 'فترة جديدة' : 'تعديل الفترة'} — ${weekdayNames[day]}'),
        content: Obx(
          () => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.login_rounded),
                title: const Text('من'),
                trailing: Text(
                  formatMinute(start.value),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                onTap: () => pick(start),
              ),
              ListTile(
                leading: const Icon(Icons.logout_rounded),
                title: const Text('إلى'),
                trailing: Text(
                  formatMinute(end.value),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                onTap: () => pick(end),
              ),
              const Text('المواعيد تُولّد كل 30 دقيقة بدءاً من بداية الفترة.', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Get.back(result: true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(
      () => h == null
          ? controller.addHours(day, start.value, end.value)
          : controller.updateHours(h, start.value, end.value),
      'تم حفظ الدوام.',
    );
  }

  Future<void> _addTimeOff() async {
    final ctx = Get.context!;
    final ct = CenterTime.instance;
    final today = ct.today(Get.find<Clock>().now());
    final from = today.addDays(1).obs;
    final to = today.addDays(1).obs;
    final fullDay = true.obs;
    final fromMin = (9 * 60).obs;
    final toMin = (13 * 60).obs;
    final reason = TextEditingController();

    Future<void> pickDate(Rx<LocalDate> target) async {
      final d = await showDatePicker(
        context: ctx,
        initialDate: DateTime(target.value.year, target.value.month, target.value.day),
        firstDate: DateTime(today.year, today.month, today.day),
        lastDate: DateTime(today.year + 1, 12, 31),
      );
      if (d != null) {
        target.value = LocalDate(d.year, d.month, d.day);
        if (to.value.isBefore(from.value)) to.value = from.value;
      }
    }

    Future<void> pickTime(RxInt target) async {
      final t = await showTimePicker(
        context: ctx,
        initialTime: TimeOfDay(hour: target.value ~/ 60, minute: target.value % 60),
      );
      if (t != null) target.value = t.hour * 60 + t.minute;
    }

    final ok = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('إضافة إجازة'),
        content: SizedBox(
          width: 400,
          child: Obx(
            () => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('أيام كاملة'),
                  value: fullDay.value,
                  onChanged: (v) => fullDay.value = v,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_rounded),
                  title: Text('من: ${dateLong(from.value)}'),
                  onTap: () => pickDate(from),
                  trailing: fullDay.value
                      ? null
                      : TextButton(onPressed: () => pickTime(fromMin), child: Text(formatMinute(fromMin.value))),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_available_rounded),
                  title: Text('إلى: ${dateLong(to.value)}'),
                  onTap: () => pickDate(to),
                  trailing: fullDay.value
                      ? null
                      : TextButton(onPressed: () => pickTime(toMin), child: Text(formatMinute(toMin.value))),
                ),
                TextField(
                  controller: reason,
                  decoration: const InputDecoration(labelText: 'السبب (داخلي، اختياري)'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Get.back(result: true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true) return;
    final DateTime? s;
    final DateTime? e;
    if (fullDay.value) {
      s = ct.startOfDayUtc(from.value);
      e = ct.startOfDayUtc(to.value.addDays(1));
    } else {
      s = ct.localToUtc(from.value, fromMin.value);
      e = ct.localToUtc(to.value, toMin.value);
    }
    if (s == null || e == null) {
      showError('الوقت المحلي المختار غير موجود بسبب انتقال زمني.');
      return;
    }
    await _run(() => controller.addTimeOff(s!, e!, reason.text), 'تمت إضافة الإجازة.');
  }
}
