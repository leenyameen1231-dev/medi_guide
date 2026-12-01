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

  static const _buildKey = 'mawidi.url_build.v1';

  static Future<ServerConfig> load() async {
    try {
      String? url = await _prefs.getString(_urlKey);
      // نسخة جديدة بعنوان مدمج مختلف: ننسى العنوان المحفوظ من النسخة القديمة.
      final builtFor = await _prefs.getString(_buildKey);
      if (builtFor != _builtIn) {
        url = null;
        await _prefs.remove(_urlKey);
        await _prefs.setString(_buildKey, _builtIn);
      }
      final mode = await _prefs.getString(_modeKey);
      final token = await _prefs.getString(_tokenKey);
      return ServerConfig._(
        url == null ? null : normalizeUrl(url),
        mode == 'local' ? BackendMode.local : BackendMode.server,
        token,
      );
    } catch (_) {
      return ServerConfig._(null, BackendMode.server, null);
    }
  }

  /// يقبل «mawidi.onrender.com» أو «https://…/» ويعيد عنواناً صالحاً.
  static String normalizeUrl(String raw) {
    var u = raw.trim().replaceAll(RegExp(r'\s'), '').replaceAll(RegExp(r'/+$'), '');
    if (u.isNotEmpty && !RegExp(r'^https?://', caseSensitive: false).hasMatch(u)) {
      final local = RegExp(r'^(localhost|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|127\.)').hasMatch(u);
      u = '${local ? 'http' : 'https'}://$u';
    }
    return u;
  }

  Future<void> setUrl(String url) async {
    final clean = normalizeUrl(url);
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
