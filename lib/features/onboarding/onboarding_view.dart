import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../shared/widgets.dart';
import '../auth/splash_view.dart';

/// شاشات الترحيب — تظهر مرة واحدة فقط بعد تثبيت التطبيق.
class Onboarding {
  static const _key = 'mawidi.onboarded.v1';

  static Future<bool> seen() async {
    try {
      return await SharedPreferencesAsync().getBool(_key) ?? false;
    } catch (_) {
      return true; // إن تعذرت القراءة لا نعطل المستخدم
    }
  }

  static Future<void> markSeen() async {
    try {
      await SharedPreferencesAsync().setBool(_key, true);
    } catch (_) {}
  }
}

class _Page {
  const _Page(this.icon, this.title, this.body);
  final IconData icon;
  final String title;
  final String body;
}

const _pages = [
  _Page(
    Icons.workspace_premium_rounded,
    'نخبة الأطباء في مكان واحد',
    'أطباء بكل الاختصاصات، مع العيادة والعنوان وأقرب موعد متاح لكل طبيب.',
  ),
  _Page(
    Icons.auto_awesome_rounded,
    'مساعد أعراض ذكي',
    'صف ما تشعر به، ويقترح لك الذكاء الاصطناعي الاختصاص المناسب والطبيب الأقرب إليك.',
  ),
  _Page(
    Icons.qr_code_2_rounded,
    'حجز فوري وتذكرة رقمية',
    'احجز من أي جهاز، وأبرز تذكرة الدخول عند الاستقبال. مواعيدك معك أينما كنت.',
  ),
];

class OnboardingView extends StatefulWidget {
  const OnboardingView({super.key});
  @override
  State<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends State<OnboardingView> {
  final _ctrl = PageController();
  int _i = 0;

  Future<void> _finish() async {
    await Onboarding.markSeen();
    Get.offAllNamed(Routes.splash);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _i == _pages.length - 1;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.heroGradient),
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.topEnd,
                child: TextButton(
                  onPressed: _finish,
                  child: const Text('تخطي', style: TextStyle(color: Colors.white70)),
                ),
              ),
              const AppLogo(size: 64),
              const SizedBox(height: 10),
              const Text(
                'Med Guide',
                textDirection: TextDirection.ltr,
                style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 0.5),
              ),
              const Text(
                'دليلك الطبي',
                style: TextStyle(color: AppColors.goldLight, fontSize: 16, fontWeight: FontWeight.w700),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _ctrl,
                  itemCount: _pages.length,
                  onPageChanged: (i) => setState(() => _i = i),
                  itemBuilder: (_, i) {
                    final p = _pages[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 140,
                            height: 140,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.05),
                              border: Border.all(color: AppColors.gold.withValues(alpha: 0.5), width: 1.5),
                            ),
                            child: ShaderMask(
                              shaderCallback: (r) => AppColors.goldGradient.createShader(r),
                              child: Icon(p.icon, size: 64, color: Colors.white),
                            ),
                          ),
                          const SizedBox(height: 34),
                          Text(
                            p.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 12),
                          const GoldDivider(),
                          const SizedBox(height: 14),
                          Text(
                            p.body,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70, fontSize: 15.5, height: 1.6),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _pages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _i ? 26 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _i ? AppColors.gold : Colors.white24,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: GoldButton(
                  icon: last ? Icons.check_rounded : Icons.arrow_back_rounded,
                  label: last ? 'ابدأ الآن' : 'التالي',
                  height: 54,
                  onTap: last
                      ? _finish
                      : () => _ctrl.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
