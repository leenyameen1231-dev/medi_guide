import 'symptom_ai.dart';

/// محلل تجريبي يعمل على الجهاز بقواعد ثابتة — لعرض الميزة دون مفتاح أو إنترنت.
/// ليس ذكاءً اصطناعياً، وتُوسم نتائجه بوضوح أنها تجريبية.
class DemoSymptomAnalyzer {
  static String normalize(String s) => s
      .replaceAll(RegExp('[ً-ْـ]'), '') // تشكيل وتطويل
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .toLowerCase();

  static bool _has(String text, List<String> words) => words.any((w) => text.contains(normalize(w)));

  static SymptomAnalysis analyze(SymptomRequest req, {required Set<String> availableSpecialties}) {
    final t = normalize(req.symptoms);
    final child = (req.age != null && req.age! < 14) || _has(t, ['طفل', 'طفلي', 'ابني', 'بنتي', 'رضيع']);

    // ── حالات إسعافية أولاً ──
    final chestPain = _has(t, ['الم صدر', 'الم في الصدر', 'وجع صدر', 'ضغط على الصدر', 'الم بالصدر']);
    final breath = _has(t, ['ضيق نفس', 'ضيق تنفس', 'صعوبه تنفس', 'صعوبه في التنفس', 'اختناق']);
    final stroke = _has(t, ['خدر مفاجئ', 'شلل', 'صعوبه كلام', 'تلعثم مفاجئ', 'ميلان الوجه']);
    final faint = _has(t, ['فقدان وعي', 'اغماء', 'غبت عن الوعي']);
    final bleed = _has(t, ['نزيف شديد', 'نزيف ما بيوقف', 'دم كثير']);
    final selfHarm = _has(t, ['انتحار', 'اذيه نفسي', 'ايذاء نفسي']);

    if (chestPain && (breath || _has(t, ['تعرق', 'الم بالذراع', 'الم في الذراع'])) ||
        stroke ||
        faint ||
        bleed ||
        breath ||
        selfHarm) {
      return SymptomAnalysis(
        isDemo: true,
        isMedical: true,
        urgency: Urgency.emergency,
        urgencyReason: selfHarm
            ? 'سلامتك أهم شيء الآن. تواصل فوراً مع الإسعاف أو شخص تثق به، ولا تبقَ وحدك.'
            : 'الأعراض المذكورة قد تدل على حالة تحتاج تدخلاً فورياً. لا تنتظر موعداً.',
        summary: 'وصفت أعراضاً تُعدّ من علامات الخطر. التوجه للطوارئ الآن هو الخيار الآمن.',
        conditions: const [],
        redFlags: const [
          'ازدياد ضيق النفس',
          'ألم صدر ينتشر للذراع أو الفك',
          'فقدان الوعي',
          'ضعف أو خدر مفاجئ في جهة من الجسم',
        ],
        specialties: [
          if (chestPain || breath) const SpecialtyPick('cardiology', 'بعد استقرار الحالة في الطوارئ، لمتابعة القلب'),
          if (stroke) const SpecialtyPick('neurology', 'لمتابعة الأعصاب بعد الطوارئ'),
          if (selfHarm) const SpecialtyPick('psychiatry', 'دعم نفسي متخصص'),
          const SpecialtyPick('general', 'للمتابعة بعد الطوارئ'),
        ],
        selfCare: const ['اتصل بالإسعاف 110 أو توجه لأقرب طوارئ', 'لا تقد السيارة بنفسك', 'ابقَ مع شخص آخر'],
        questions: const [],
      );
    }

    final rules = <_Rule>[
      _Rule(
        ['اسنان', 'اسناني', 'سني', 'ضرس', 'لثه', 'الفك'],
        'dental',
        'ألم الأسنان واللثة يحتاج طبيب أسنان',
        Urgency.soon,
        const [
          PossibleCondition('تسوس الأسنان', 'high', 'أشيع سبب لألم الأسنان، ويزيد مع الحلو والبارد.'),
          PossibleCondition('التهاب اللثة', 'medium', 'قد يسبب نزفاً خفيفاً وتورماً عند التفريش.'),
        ],
        const ['المضمضة بماء دافئ وملح', 'تجنب الأطعمة الباردة جداً والحلوة'],
      ),
      _Rule(
        ['اذني', 'الاذن', 'اذنه', 'سمع', 'طنين'],
        'ent',
        'أعراض الأذن والسمع من اختصاص الأنف والأذن والحنجرة',
        Urgency.soon,
        const [PossibleCondition('التهاب الأذن', 'high', 'شائع بعد الرشح، ويسبب ألماً وانسداداً في الأذن.')],
        const ['لا تُدخل أعواد القطن في الأذن', 'تجنب دخول الماء إلى الأذن'],
      ),
      _Rule(
        ['حلق', 'بلع', 'لوزات', 'بحه', 'جيوب'],
        'ent',
        'أعراض الحلق والجيوب',
        Urgency.soon,
        const [
          PossibleCondition('التهاب البلعوم', 'high', 'غالباً فيروسي ويتحسن خلال أيام.'),
          PossibleCondition('التهاب اللوزتين', 'medium', 'قد يحتاج فحصاً لمعرفة إن كان جرثومياً.'),
        ],
        const ['شرب السوائل الدافئة', 'الغرغرة بماء وملح', 'الراحة'],
      ),
      _Rule(
        ['عيني', 'العين', 'عيون', 'عيوني', 'النظر', 'نظري', 'رؤيه', 'جفن'],
        'ophthalmology',
        'أعراض العين تحتاج طبيب عيون',
        Urgency.soon,
        const [PossibleCondition('التهاب الملتحمة', 'medium', 'يسبب احمراراً وحكة وإفرازات.')],
        const ['لا تفرك العين', 'اغسل يديك باستمرار'],
      ),
      _Rule(
        ['جلد', 'طفح', 'حكه', 'حبوب', 'اكزيما', 'بقع', 'تساقط الشعر'],
        'dermatology',
        'الأعراض الجلدية من اختصاص الجلدية',
        Urgency.routine,
        const [
          PossibleCondition('التهاب جلد تحسسي', 'medium', 'قد يكون من مادة جديدة لامست الجلد.'),
          PossibleCondition('إكزيما', 'low', 'جفاف وحكة متكررة.'),
        ],
        const ['استخدم مرطباً لطيفاً دون عطور', 'تجنب الحك'],
      ),
      _Rule(
        ['ركبه', 'ظهري', 'اسفل الظهر', 'الم الظهر', 'مفصل', 'كتف', 'رقبه', 'التواء', 'كسر', 'عضل'],
        'orthopedics',
        'آلام المفاصل والظهر من اختصاص العظمية',
        Urgency.routine,
        const [
          PossibleCondition('شد عضلي', 'high', 'شائع بعد مجهود أو وضعية خاطئة.'),
          PossibleCondition('التهاب مفصل', 'medium', 'يسبب ألماً وتيبساً خاصة صباحاً.'),
        ],
        const ['الراحة وتجنب حمل الأوزان', 'كمادات باردة أول يومين'],
      ),
      _Rule(
        ['خفقان', 'ضغط الدم', 'ضغطي', 'القلب', 'قلبي', 'دقات'],
        'cardiology',
        'أعراض القلب والضغط',
        Urgency.urgent,
        const [PossibleCondition('اضطراب نظم القلب', 'medium', 'يحتاج تخطيط قلب للتأكد.')],
        const ['قِس ضغطك إن أمكن وسجّل القراءات', 'خفف الكافيين'],
      ),
      _Rule(
        ['بطن', 'معده', 'اسهال', 'اقياء', 'استفراغ', 'غثيان', 'امساك', 'حرقه'],
        'gastroenterology',
        'أعراض الجهاز الهضمي',
        Urgency.soon,
        const [
          PossibleCondition('التهاب معدة وأمعاء', 'high', 'غالباً عدوى عابرة تتحسن خلال أيام.'),
          PossibleCondition('ارتداد معدي', 'medium', 'حرقة تزيد بعد الأكل وعند الاستلقاء.'),
        ],
        const ['شرب السوائل بكثرة لتجنب الجفاف', 'وجبات خفيفة'],
      ),
      _Rule(
        ['صداع', 'دوخه', 'دوار', 'وجع راس', 'الم راس', 'راسي'],
        'general',
        'الصداع والدوخة يبدأ تقييمها عند الطبيب العام',
        Urgency.routine,
        const [
          PossibleCondition('صداع توتري', 'high', 'الأشيع، ويرتبط بالتعب وقلة النوم.'),
          PossibleCondition('صداع نصفي', 'medium', 'نابض في جهة واحدة مع حساسية للضوء.'),
        ],
        const ['الراحة في مكان هادئ', 'شرب الماء', 'تنظيم النوم'],
      ),
      _Rule(
        ['حراره', 'سخونه', 'سعال', 'كحه', 'رشح', 'زكام', 'تعب', 'رجفه'],
        'general',
        'الحرارة والسعال يبدأ تقييمها عند الطبيب العام',
        Urgency.soon,
        const [
          PossibleCondition('عدوى فيروسية (رشح أو إنفلونزا)', 'high', 'الأشيع، وتتحسن خلال أسبوع.'),
          PossibleCondition('التهاب قصبات', 'low', 'إن استمر السعال أكثر من أسبوعين.'),
        ],
        const ['الراحة والسوائل', 'خافض حرارة متاح دون وصفة حسب التعليمات'],
      ),
    ];

    final matched = rules.where((r) => _has(t, r.keywords)).toList();
    final picks = <SpecialtyPick>[];
    void pick(String id, String reason) {
      if (!picks.any((p) => p.id == id)) picks.add(SpecialtyPick(id, reason));
    }

    if (child) pick('pediatrics', 'العمر يجعل طبيب الأطفال الخيار الأول');
    for (final r in matched) {
      pick(r.specialty, r.reason);
    }
    // الاختصاص غير المتاح: اقترح الطبيب العام كبديل
    if (picks.isEmpty || !picks.any((p) => availableSpecialties.contains(p.id))) {
      pick('general', 'للتقييم الأولي وتحويلك للاختصاص المناسب');
    }

    if (matched.isEmpty && !child) {
      if (t.trim().length < 6) {
        return SymptomAnalysis(
          isDemo: true,
          isMedical: false,
          urgency: Urgency.routine,
          urgencyReason: '',
          summary: 'اكتب وصفاً أوضح لما تشعر به: مكان الألم، ومنذ متى، وما الذي يزيده.',
          conditions: const [],
          redFlags: const [],
          specialties: const [],
          selfCare: const [],
          questions: const [],
        );
      }
    }

    final urgency = matched.isEmpty
        ? Urgency.routine
        : matched.map((r) => r.urgency).reduce((a, b) => a.index < b.index ? a : b);
    final longDuration = req.duration == 'أكثر من أسبوع' || req.duration == 'أكثر من شهر';

    return SymptomAnalysis(
      isDemo: true,
      isMedical: true,
      urgency: urgency,
      urgencyReason: longDuration
          ? 'استمرار الأعراض مدة طويلة يستدعي مراجعة الطبيب.'
          : 'لا تظهر في وصفك علامات خطر واضحة.',
      summary: matched.isEmpty
          ? 'لم يتعرف الوضع التجريبي على نمط محدد في وصفك، لذا ننصح بالبدء بطبيب عام.'
          : 'بحسب الكلمات في وصفك، الأقرب أن تكون الأعراض متعلقة بـ: ${matched.map((r) => r.reason).toSet().join('، ')}.',
      conditions: [for (final r in matched.take(2)) ...r.conditions].take(4).toList(),
      redFlags: const ['صعوبة في التنفس', 'ألم صدر شديد', 'حرارة فوق 39.5 لا تنخفض', 'تشوش أو فقدان وعي'],
      specialties: picks,
      selfCare: [for (final r in matched.take(2)) ...r.selfCare].take(4).toList(),
      questions: const ['ما سبب الأعراض برأيك؟', 'هل أحتاج تحاليل أو صور؟', 'متى يجب أن أعود إن لم أتحسن؟'],
    );
  }
}

class _Rule {
  const _Rule(this.keywords, this.specialty, this.reason, this.urgency, this.conditions, this.selfCare);
  final List<String> keywords;
  final String specialty;
  final String reason;
  final Urgency urgency;
  final List<PossibleCondition> conditions;
  final List<String> selfCare;
}
