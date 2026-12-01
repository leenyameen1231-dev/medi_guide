import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/specialties.dart';
import '../remote/server_config.dart';
import 'demo_analyzer.dart';

/// الاتصال الوحيد بالشبكة في التطبيق: خادم موعدي لتحليل الأعراض.
/// المفتاح موجود على الخادم فقط، ولا يُرسل أي معرف أو اسم للمريض.

enum Urgency { emergency, urgent, soon, routine }

extension UrgencyX on Urgency {
  String get label => switch (this) {
    Urgency.emergency => 'حالة إسعافية',
    Urgency.urgent => 'تحتاج طبيباً خلال 24 ساعة',
    Urgency.soon => 'راجع الطبيب خلال أيام',
    Urgency.routine => 'موعد عادي',
  };
}

class PossibleCondition {
  const PossibleCondition(this.name, this.likelihood, this.explanation);
  final String name;
  final String likelihood; // high | medium | low
  final String explanation;

  String get likelihoodLabel => switch (likelihood) {
    'high' => 'احتمال مرتفع',
    'medium' => 'احتمال متوسط',
    _ => 'احتمال منخفض',
  };
}

class SpecialtyPick {
  const SpecialtyPick(this.id, this.reason);
  final String id;
  final String reason;
}

class SymptomAnalysis {
  const SymptomAnalysis({
    this.isDemo = false,
    required this.isMedical,
    required this.urgency,
    required this.urgencyReason,
    required this.summary,
    required this.conditions,
    required this.redFlags,
    required this.specialties,
    required this.selfCare,
    required this.questions,
  });

  /// نتيجة من الوضع التجريبي (قواعد على الجهاز) وليست من الذكاء الاصطناعي.
  final bool isDemo;
  final bool isMedical;
  final Urgency urgency;
  final String urgencyReason;
  final String summary;
  final List<PossibleCondition> conditions;
  final List<String> redFlags;
  final List<SpecialtyPick> specialties;
  final List<String> selfCare;
  final List<String> questions;

  factory SymptomAnalysis.fromJson(Map<String, Object?> j) {
    List<String> strings(String k) => ((j[k] as List?) ?? const []).map((e) => '$e').toList();
    List<Map<String, Object?>> objs(String k) =>
        ((j[k] as List?) ?? const []).map((e) => (e as Map).cast<String, Object?>()).toList();
    return SymptomAnalysis(
      isMedical: j['is_medical'] as bool? ?? true,
      urgency: Urgency.values.asNameMap()[j['urgency']] ?? Urgency.routine,
      urgencyReason: j['urgency_reason'] as String? ?? '',
      summary: j['summary'] as String? ?? '',
      conditions: [
        for (final c in objs('possible_conditions'))
          PossibleCondition('${c['name']}', '${c['likelihood']}', '${c['explanation'] ?? ''}'),
      ],
      redFlags: strings('red_flags'),
      specialties: [
        for (final s in objs('recommended_specialties')) SpecialtyPick('${s['id']}', '${s['reason'] ?? ''}'),
      ],
      selfCare: strings('self_care'),
      questions: strings('questions_for_doctor'),
    );
  }
}

class AiFailure implements Exception {
  AiFailure(this.message, {this.serverUnavailable = false});
  final String message;

  /// الخادم غير متاح أو غير مُعدّ — يمكن اقتراح الوضع التجريبي.
  final bool serverUnavailable;
  @override
  String toString() => message;
}

class SymptomRequest {
  const SymptomRequest({required this.symptoms, this.age, this.sex, this.duration});
  final String symptoms;
  final int? age;
  final String? sex; // male | female
  final String? duration;
}

class SymptomAiClient {
  SymptomAiClient({http.Client? httpClient, ServerConfig? config})
    : _http = httpClient ?? http.Client(),
      _config = config ?? ServerConfig.memory();
  final http.Client _http;
  final ServerConfig _config;

  static const _demoKey = 'mawidi.ai_demo_mode.v1';
  SharedPreferencesAsync? _p;
  SharedPreferencesAsync get _prefs => _p ??= SharedPreferencesAsync();
  bool? _demo;

  /// الوضع التجريبي: تحليل بقواعد ثابتة على الجهاز دون خادم أو مفتاح.
  Future<bool> demoMode() async {
    if (_demo != null) return _demo!;
    try {
      _demo = await _prefs.getBool(_demoKey);
    } catch (_) {}
    return _demo ??= false;
  }

  Future<void> setDemoMode(bool v) async {
    _demo = v;
    try {
      await _prefs.setBool(_demoKey, v);
    } catch (_) {}
  }

  /// نفس عنوان سيرفر البيانات.
  Future<String> serverUrl() async => _config.url;
  Future<void> setServerUrl(String url) => _config.setUrl(url);

  Future<SymptomAnalysis> analyze(SymptomRequest req, {required Set<String> availableSpecialties}) async {
    if (await demoMode()) {
      await Future<void>.delayed(const Duration(milliseconds: 900)); // إحساس بالمعالجة
      return DemoSymptomAnalyzer.analyze(req, availableSpecialties: availableSpecialties);
    }
    final base = await serverUrl();
    final body = jsonEncode({
      'symptoms': req.symptoms.trim(),
      'age': req.age,
      'sex': req.sex,
      'duration': req.duration,
      'specialties': [
        for (final s in specialties) {'id': s.id, 'name': s.name, 'available': availableSpecialties.contains(s.id)},
      ],
    });
    http.Response res;
    try {
      res = await _http
          .post(Uri.parse('$base/analyze'), headers: {'Content-Type': 'application/json'}, body: body)
          .timeout(const Duration(seconds: 90));
    } on TimeoutException {
      throw AiFailure('استغرق التحليل وقتاً طويلاً. حاول مجدداً.');
    } catch (_) {
      throw AiFailure(
        'تعذر الاتصال بخادم التحليل. تأكد من الإنترنت ومن تشغيل الخادم ($base).',
        serverUnavailable: true,
      );
    }
    if (res.statusCode == 200) {
      try {
        return SymptomAnalysis.fromJson((jsonDecode(utf8.decode(res.bodyBytes)) as Map).cast<String, Object?>());
      } catch (_) {
        throw AiFailure('وصل رد غير مفهوم من خادم التحليل.');
      }
    }
    String code = '';
    try {
      code = '${(jsonDecode(res.body) as Map)['error']}';
    } catch (_) {}
    throw AiFailure(serverUnavailable: code == 'ai_not_configured' || res.statusCode == 503, switch (code) {
      'rate_limited' => 'طلبات كثيرة خلال وقت قصير. انتظر دقيقة ثم حاول.',
      'invalid_request' => 'اكتب وصفاً للأعراض من 3 أحرف على الأقل (وحتى 2000 حرف).',
      'ai_not_configured' => 'خادم التحليل غير مُعدّ بعد (مفتاح Claude غير مضبوط).',
      'refusal' => 'لم يتمكن المساعد من تحليل هذا الوصف. جرّب صياغة أخرى أو احجز مع طبيب عام.',
      _ => 'حدث خطأ في خادم التحليل (${res.statusCode}). حاول لاحقاً.',
    });
  }
}
