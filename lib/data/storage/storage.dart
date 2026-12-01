import 'package:shared_preferences/shared_preferences.dart';

/// تخزين محلي بسيط يعمل دون شبكة ويستمر بعد إعادة التشغيل.
abstract class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

class SharedPrefsStore implements KeyValueStore {
  SharedPreferencesAsync? _prefs;
  SharedPreferencesAsync get _p => _prefs ??= SharedPreferencesAsync();

  @override
  Future<String?> read(String key) => _p.getString(key);

  @override
  Future<void> write(String key, String value) => _p.setString(key, value);

  @override
  Future<void> remove(String key) => _p.remove(key);
}

/// تخزين في الذاكرة للاختبارات — يحاكي إعادة التشغيل بإنشاء مصدر جديد على نفس المخزن.
class MemoryStore implements KeyValueStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> remove(String key) async => data.remove(key);
}

/// أدوات محاكاة الأعطال (02 — الحفظ والتداخل، FR-25).
class FaultInjector {
  /// تأخير اصطناعي لكل عملية قراءة.
  Duration readDelay = Duration.zero;

  /// تأخير اصطناعي لكل عملية كتابة — يفيد اختبار التداخل.
  Duration writeDelay = Duration.zero;

  /// فشل كل القراءات حتى الإيقاف.
  bool failReads = false;

  /// فشل كل الكتابات حتى الإيقاف (لا يُحفظ شيء).
  bool failWrites = false;

  /// الحفظ ينجح لكن الرد يُفقد مرة واحدة.
  bool loseNextResponse = false;

  void clear() {
    readDelay = Duration.zero;
    writeDelay = Duration.zero;
    failReads = false;
    failWrites = false;
    loseNextResponse = false;
  }

  bool get anyActive =>
      readDelay > Duration.zero || writeDelay > Duration.zero || failReads || failWrites || loseNextResponse;
}
