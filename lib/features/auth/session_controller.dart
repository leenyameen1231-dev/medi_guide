import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../core/errors.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../onboarding/onboarding_view.dart';

/// يدير الجلسة المحلية (FR-01/02/24). الدور يأتي دائماً من المصدر.
class SessionController extends GetxController {
  SessionController();

  /// يُقرأ في كل مرة لأن مصدر البيانات قد يتبدل (سيرفر ↔ جهاز).
  AuthRepository get _repo => Get.find<AuthRepository>();
  bool get usesRealAccounts => _repo.usesRealAccounts;

  final session = Rxn<SessionInfo>();
  final startupError = Rxn<AppFailure>();

  Role? get role => session.value?.role;
  bool get isGuest => session.value == null;

  /// استعادة الجلسة عند الإقلاع.
  Future<void> restore() async {
    startupError.value = null;
    try {
      if (!await Onboarding.seen()) {
        Get.offAllNamed(Routes.welcome);
        return;
      }
      session.value = await _repo.restore();
      Get.offAllNamed(session.value == null ? Routes.accounts : Routes.home);
    } catch (e) {
      startupError.value = AppFailure.wrap(e);
    }
  }

  Future<void> select(String accountId) async {
    final s = await _repo.select(accountId);
    _clearFeatureState();
    session.value = s;
    Get.offAllNamed(Routes.home);
  }

  /// تسجيل الدخول برقم الموبايل وكلمة السر (السيرفر).
  Future<void> login(String phone, String password) async {
    final s = await _repo.login(phone, password);
    _clearFeatureState();
    session.value = s;
    Get.offAllNamed(Routes.home);
  }

  /// حساب مراجع جديد. الدور دائماً «مراجع».
  Future<void> register(String name, String phone, String password) async {
    final s = await _repo.register(name, phone, password);
    _clearFeatureState();
    session.value = s;
    Get.offAllNamed(Routes.home);
  }

  /// المتابعة كزائر: يتصفح الكتالوج فقط (D-08).
  void continueAsGuest() {
    _clearFeatureState();
    session.value = null;
    Get.offAllNamed(Routes.home);
  }

  Future<void> signOut() async {
    await _repo.signOut();
    _clearFeatureState();
    session.value = null;
    Get.offAllNamed(Routes.accounts);
  }

  Future<void> switchAccount() async {
    if (usesRealAccounts && session.value != null) return signOut();
    _clearFeatureState();
    Get.offAllNamed(Routes.accounts);
  }

  Future<void> updateName(String name) async {
    await _repo.updateName(name);
    session.value = await _repo.restore();
  }

  Future<void> resetDemo() async {
    await _repo.resetDemo();
    _clearFeatureState();
    session.value = null;
    Get.offAllNamed(Routes.accounts);
  }

  /// حذف كل ViewModels الخاصة بالحساب السابق لمنع تسرب الحالة (AC-DEMO-01).
  void _clearFeatureState() => Routes.disposeFeatureControllers();
}
