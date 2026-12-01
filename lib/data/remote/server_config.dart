import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum BackendMode { server, local }

/// عنوان السيرفر ومصدر البيانات ورمز الجلسة — كلها محفوظة على الجهاز.
class ServerConfig {
  ServerConfig._(this._url, this.mode, this._token);

  static const _urlKey = 'mawidi.ai_server_url.v1';
  static const _modeKey = 'mawidi.backend.v1';
  static const _tokenKey = 'mawidi.token.v1';

  /// يمكن تثبيته عند البناء: --dart-define=SERVER_URL=https://api.example.com
  static const _builtIn = String.fromEnvironment('SERVER_URL');

  /// وإلا: المتصفح على نفس الجهاز، ومحاكي أندرويد يصل للكمبيوتر عبر 10.0.2.2.
  static String get defaultUrl =>
      _builtIn.isNotEmpty ? _builtIn : (kIsWeb ? 'http://localhost:8787' : 'http://10.0.2.2:8787');

  static SharedPreferencesAsync? _p;
  static SharedPreferencesAsync get _prefs => _p ??= SharedPreferencesAsync();

  String? _url;
  BackendMode mode;
  String? _token;

  String get url => _url ?? defaultUrl;
  String? get token => _token;

  /// للاختبارات: إعداد في الذاكرة دون تخزين.
  factory ServerConfig.memory({String? url, BackendMode mode = BackendMode.local}) => ServerConfig._(url, mode, null);

  static Future<ServerConfig> load() async {
    try {
      final url = await _prefs.getString(_urlKey);
      final mode = await _prefs.getString(_modeKey);
      final token = await _prefs.getString(_tokenKey);
      return ServerConfig._(url, mode == 'local' ? BackendMode.local : BackendMode.server, token);
    } catch (_) {
      return ServerConfig._(null, BackendMode.server, null);
    }
  }

  Future<void> setUrl(String url) async {
    final clean = url.trim().replaceAll(RegExp(r'/+$'), '');
    _url = clean.isEmpty ? null : clean;
    try {
      _url == null ? await _prefs.remove(_urlKey) : await _prefs.setString(_urlKey, _url!);
    } catch (_) {}
  }

  Future<void> setMode(BackendMode m) async {
    mode = m;
    try {
      await _prefs.setString(_modeKey, m.name);
    } catch (_) {}
  }

  Future<void> setToken(String? t) async {
    _token = t;
    try {
      t == null ? await _prefs.remove(_tokenKey) : await _prefs.setString(_tokenKey, t);
    } catch (_) {}
  }
}
