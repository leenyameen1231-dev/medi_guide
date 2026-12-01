import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/di.dart';
import '../../data/remote/server_config.dart';
import '../../shared/widgets.dart';
import 'session_controller.dart';
import 'splash_view.dart';

/// تسجيل الدخول برقم الموبايل وكلمة السر، أو إنشاء حساب مراجع جديد.
/// بعد أول دخول يُحفظ رمز الجلسة ويفتح التطبيق مباشرة في المرات التالية.
class LoginView extends StatefulWidget {
  const LoginView({super.key});
  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _session = Get.find<SessionController>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _password2 = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _phone, _password, _password2]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final phone = _phone.text.trim(), pw = _password.text;
    String? err;
    if (_register && _name.text.trim().length < 2) err = 'اكتب اسمك الكامل.';
    if (phone.isEmpty) err ??= 'اكتب رقم الموبايل.';
    if (pw.length < (_register ? 6 : 1)) err ??= _register ? 'كلمة السر 6 أحرف على الأقل.' : 'اكتب كلمة السر.';
    if (_register && pw != _password2.text) err ??= 'كلمتا السر غير متطابقتين.';
    if (err != null) return setState(() => _error = err);

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _register ? await _session.register(_name.text.trim(), phone, pw) : await _session.login(phone, pw);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(tooltip: 'إعدادات السيرفر', icon: const Icon(Icons.dns_outlined), onPressed: showServerSettings),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              children: [
                const Center(child: AppLogo(size: 72)),
                const SizedBox(height: 14),
                Text(
                  _register ? 'إنشاء حساب جديد' : 'تسجيل الدخول',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  _register ? 'سجّل مرة واحدة واحجز مواعيدك من أي جهاز' : 'مرة واحدة فقط — بعدها يفتح التطبيق مباشرة',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 22),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('دخول')),
                    ButtonSegment(value: true, label: Text('حساب جديد')),
                  ],
                  selected: {_register},
                  onSelectionChanged: (s) => setState(() {
                    _register = s.first;
                    _error = null;
                  }),
                ),
                const SizedBox(height: 18),
                if (_register) ...[
                  TextField(
                    controller: _name,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'الاسم الكامل',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'رقم الموبايل',
                    hintText: '09xxxxxxxx',
                    prefixIcon: Icon(Icons.phone_iphone_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: _hide,
                  textInputAction: _register ? TextInputAction.next : TextInputAction.done,
                  onSubmitted: (_) => _register ? null : _submit(),
                  decoration: InputDecoration(
                    labelText: 'كلمة السر',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _hide = !_hide),
                    ),
                  ),
                ),
                if (_register) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password2,
                    obscureText: _hide,
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(
                      labelText: 'تأكيد كلمة السر',
                      prefixIcon: Icon(Icons.lock_outline_rounded),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(_error!, style: TextStyle(color: cs.error)),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                        )
                      : Text(_register ? 'إنشاء الحساب' : 'دخول'),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: _session.continueAsGuest,
                  icon: const Icon(Icons.travel_explore_rounded),
                  label: const Text('تصفح الأطباء والخدمات دون حساب'),
                ),
                if (!_register)
                  Text(
                    'حسابات الأطباء والإدارة يُنشئها مدير المركز.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ضبط عنوان السيرفر ومصدر البيانات — متاح من شاشة الدخول ومن «حسابي».
Future<void> showServerSettings() async {
  final cfg = Get.find<ServerConfig>();
  final url = TextEditingController(text: cfg.url);
  final mode = cfg.mode.obs;
  final ok = await Get.dialog<bool>(
    AlertDialog(
      title: const Text('إعدادات السيرفر'),
      content: SizedBox(
        width: 420,
        child: Obx(
          () => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RadioGroup<BackendMode>(
                groupValue: mode.value,
                onChanged: (v) => mode.value = v ?? BackendMode.server,
                child: const Column(
                  children: [
                    RadioListTile(
                      value: BackendMode.server,
                      contentPadding: EdgeInsets.zero,
                      title: Text('السيرفر المشترك'),
                      subtitle: Text('الحجوزات تظهر على كل الأجهزة', style: TextStyle(fontSize: 12)),
                    ),
                    RadioListTile(
                      value: BackendMode.local,
                      contentPadding: EdgeInsets.zero,
                      title: Text('على هذا الجهاز فقط (تجريبي)'),
                      subtitle: Text('بدون إنترنت، وبحسابات تجريبية جاهزة', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: url,
                enabled: mode.value == BackendMode.server,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'عنوان السيرفر', hintText: 'http://192.168.1.10:8787'),
              ),
              const SizedBox(height: 6),
              const Text(
                'الكمبيوتر نفسه: http://localhost:8787 — محاكي أندرويد: http://10.0.2.2:8787 — موبايل على نفس الواي فاي: عنوان IP للكمبيوتر.',
                style: TextStyle(fontSize: 11.5),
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
  final urlChanged = url.text.trim() != cfg.url;
  await cfg.setUrl(url.text);
  if (mode.value != cfg.mode || urlChanged) {
    if (urlChanged) await cfg.setToken(null);
    await switchBackend(mode.value);
  }
  showSuccess('تم حفظ الإعدادات.');
}
