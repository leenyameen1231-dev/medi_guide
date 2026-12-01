import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/specialties.dart';
import '../../data/ai/symptom_ai.dart';
import '../doctors/doctor_widgets.dart';
import '../doctors/location_controller.dart';
import 'symptoms_controller.dart';

class SymptomsView extends GetView<SymptomsController> {
  const SymptomsView({super.key, this.standalone = false});

  /// true عند فتحها كصفحة مستقلة (مع شريط عنوان).
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    final body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            const _Intro(),
            const SizedBox(height: 14),
            const _Form(),
            const SizedBox(height: 16),
            Obx(() {
              final err = controller.error.value;
              if (err == null) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Banner(text: err, color: Theme.of(context).colorScheme.error, icon: Icons.error_outline_rounded),
                  if (controller.offerDemo.value)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: OutlinedButton.icon(
                        onPressed: controller.switchToDemoAndRetry,
                        icon: const Icon(Icons.science_outlined),
                        label: const Text('جرّب الوضع التجريبي (بدون إنترنت)'),
                      ),
                    ),
                ],
              );
            }),
            Obx(() => controller.analyzing.value ? const _Analyzing() : const SizedBox.shrink()),
            Obx(() {
              final a = controller.analysis.value;
              return a == null ? const SizedBox.shrink() : _Result(analysis: a);
            }),
          ],
        ),
      ),
    );
    if (!standalone) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('تحليل الأعراض')),
      body: body,
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro();
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: AppColors.heroGradient,
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
      ),
      child: const Row(
        children: [
          Icon(Icons.auto_awesome_rounded, color: AppColors.goldLight, size: 36),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مساعد الأعراض الذكي',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18),
                ),
                SizedBox(height: 4),
                Text(
                  'صف ما تشعر به، وسيحلله الذكاء الاصطناعي ويرشح لك الاختصاص والطبيب الأقرب. التحليل استرشادي ولا يغني عن الطبيب.',
                  style: TextStyle(color: Colors.white70, height: 1.4, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Form extends GetView<SymptomsController> {
  const _Form();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('ماذا تشعر؟', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            TextField(
              controller: controller.text,
              minLines: 3,
              maxLines: 7,
              maxLength: 2000,
              decoration: const InputDecoration(
                hintText: 'مثال: عندي حرارة 38.5 وصداع وألم في الحلق منذ يومين، ويزيد الألم عند البلع…',
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in SymptomsController.quickSymptoms)
                  ActionChip(
                    label: Text(s),
                    onPressed: () => controller.addQuick(s),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: controller.age,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'العمر', suffixText: 'سنة'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Obx(
                    () => SegmentedButton<String?>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'male', label: Text('ذكر')),
                        ButtonSegment(value: 'female', label: Text('أنثى')),
                      ],
                      emptySelectionAllowed: true,
                      selected: {if (controller.sex.value != null) controller.sex.value},
                      onSelectionChanged: (s) => controller.sex.value = s.isEmpty ? null : s.first,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('منذ متى؟', style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 6),
            Obx(
              () => Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final d in SymptomsController.durations)
                    ChoiceChip(
                      label: Text(d),
                      selected: controller.duration.value == d,
                      onSelected: (v) => controller.duration.value = v ? d : null,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const LocationBar(),
            const SizedBox(height: 6),
            Obx(
              () => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.science_outlined),
                title: const Text('الوضع التجريبي'),
                subtitle: const Text(
                  'تحليل بقواعد ثابتة على الجهاز، بدون إنترنت وبدون ذكاء اصطناعي',
                  style: TextStyle(fontSize: 12),
                ),
                value: controller.demoMode.value,
                onChanged: controller.setDemoMode,
              ),
            ),
            Obx(
              () => CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: controller.consentGiven.value,
                onChanged: (v) => controller.consentGiven.value = v ?? false,
                title: const Text(
                  'أوافق على إرسال وصف الأعراض (دون اسمي أو بياناتي) إلى خدمة الذكاء الاصطناعي لتحليلها.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Obx(() {
              final busy = controller.analyzing.value;
              return FilledButton.icon(
                onPressed: busy || !(controller.consentGiven.value || controller.demoMode.value)
                    ? null
                    : controller.analyze,
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.auto_awesome_rounded),
                label: Text(busy ? 'جارٍ التحليل…' : 'حلّل الأعراض'),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _Analyzing extends StatelessWidget {
  const _Analyzing();
  @override
  Widget build(BuildContext context) => const Card(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 14),
          Text('يقرأ المساعد الأعراض ويقارنها بالاختصاصات…', textAlign: TextAlign.center),
          SizedBox(height: 4),
          Text('قد يستغرق ذلك حتى نصف دقيقة.', style: TextStyle(fontSize: 12)),
        ],
      ),
    ),
  );
}

class _Result extends GetView<SymptomsController> {
  const _Result({required this.analysis});
  final SymptomAnalysis analysis;

  Color _urgencyColor(Urgency u) => switch (u) {
    Urgency.emergency => const Color(0xFFC62828),
    Urgency.urgent => const Color(0xFFE65100),
    Urgency.soon => const Color(0xFFF9A825),
    Urgency.routine => AppColors.completed,
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final a = analysis;
    final color = _urgencyColor(a.urgency);

    if (!a.isMedical) {
      return _Banner(text: a.summary, color: cs.primary, icon: Icons.info_outline_rounded);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (a.isDemo)
          const _Banner(
            text: 'نتيجة تجريبية: هذا التحليل من قواعد ثابتة على الجهاز وليس من الذكاء الاصطناعي. للعرض فقط.',
            color: Color(0xFF6A4FB3),
            icon: Icons.science_rounded,
          ),
        if (a.urgency == Urgency.emergency) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: [
                const Row(
                  children: [
                    Icon(Icons.emergency_rounded, color: Colors.white, size: 32),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'قد تكون حالة إسعافية',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(a.urgencyReason, style: const TextStyle(color: Colors.white, height: 1.4)),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: color),
                  onPressed: () => launchUrl(Uri(scheme: 'tel', path: '110')),
                  icon: const Icon(Icons.call_rounded),
                  label: const Text('اتصل بالإسعاف 110'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ] else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                Icon(Icons.speed_rounded, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.urgency.label,
                        style: TextStyle(color: color, fontWeight: FontWeight.w900),
                      ),
                      if (a.urgencyReason.isNotEmpty)
                        Text(a.urgencyReason, style: const TextStyle(fontSize: 13, height: 1.4)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        _Section(
          icon: Icons.summarize_rounded,
          title: 'ملخص التحليل',
          child: Text(a.summary, style: const TextStyle(height: 1.6)),
        ),
        if (a.conditions.isNotEmpty)
          _Section(
            icon: Icons.biotech_rounded,
            title: 'احتمالات ممكنة',
            child: Column(
              children: [
                for (final c in a.conditions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 3),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: (c.likelihood == 'high' ? cs.primary : cs.outline).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            c.likelihoodLabel,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text(
                                c.explanation,
                                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13, height: 1.4),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        if (a.redFlags.isNotEmpty)
          _Section(
            icon: Icons.warning_amber_rounded,
            iconColor: const Color(0xFFC62828),
            title: 'اذهب للطوارئ فوراً إذا ظهر:',
            child: _Bullets(a.redFlags),
          ),
        _Section(
          icon: Icons.medical_services_rounded,
          title: 'الأطباء المقترحون لك',
          child: Obx(() {
            final recs = controller.recommendations;
            final missing = controller.missingSpecialties;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in a.specialties)
                      Chip(
                        avatar: Icon(specialtyById(p.id).icon, size: 16),
                        label: Text(specialtyById(p.id).name),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                if (missing.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'لا يوجد حالياً في التطبيق طبيب باختصاص: ${missing.map((m) => specialtyById(m).name).join('، ')}.',
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                ],
                const SizedBox(height: 10),
                const LocationBar(),
                const SizedBox(height: 10),
                if (recs.isEmpty)
                  const Text('لم نجد طبيباً متاحاً بهذه الاختصاصات. يمكنك البدء بطبيب عام من الصفحة الرئيسية.')
                else
                  for (var i = 0; i < recs.length && i < 6; i++) ...[
                    DoctorCard(
                      staff: recs[i].staff,
                      distanceKm: recs[i].distanceKm,
                      nextSlot: recs[i].nextSlot,
                      badge: i == 0 ? 'الأنسب لك' : null,
                      note: recs[i].reason,
                    ),
                    const SizedBox(height: 8),
                  ],
              ],
            );
          }),
        ),
        if (a.selfCare.isNotEmpty)
          _Section(icon: Icons.self_improvement_rounded, title: 'ريثما ترى الطبيب', child: _Bullets(a.selfCare)),
        if (a.questions.isNotEmpty)
          _Section(icon: Icons.help_outline_rounded, title: 'أسئلة تطرحها على طبيبك', child: _Bullets(a.questions)),
        const SizedBox(height: 4),
        Text(
          'هذا التحليل آلي واسترشادي، وليس تشخيصاً طبياً ولا يغني عن زيارة الطبيب. عند الشك أو تفاقم الأعراض راجع الطوارئ.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, height: 1.5),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: controller.reset,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('تحليل جديد'),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.title, required this.child, this.iconColor});
  final IconData icon;
  final String title;
  final Widget child;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: iconColor ?? Theme.of(context).colorScheme.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    ),
  );
}

class _Bullets extends StatelessWidget {
  const _Bullets(this.items);
  final List<String> items;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final t in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('•  ', style: TextStyle(fontWeight: FontWeight.w900)),
              Expanded(child: Text(t, style: const TextStyle(height: 1.45))),
            ],
          ),
        ),
    ],
  );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.color, required this.icon});
  final String text;
  final Color color;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(color: color, height: 1.4)),
        ),
      ],
    ),
  );
}
