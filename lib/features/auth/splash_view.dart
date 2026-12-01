import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../shared/widgets.dart';
import '../../core/errors.dart';
import 'login_view.dart';
import 'session_controller.dart';

class SplashView extends StatefulWidget {
  const SplashView({super.key});
  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> {
  final session = Get.find<SessionController>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => session.restore());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.heroGradient),
        child: Center(
          child: Obx(() {
            final err = session.startupError.value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppLogo(size: 88, onPrimary: true),
                const SizedBox(height: 18),
                const Text(
                  'Med Guide',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800, letterSpacing: 0.5),
                ),
                const Text(
                  'دليلك الطبي',
                  style: TextStyle(color: AppColors.goldLight, fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text('احجز موعدك مع طبيبك بسهولة', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 32),
                if (err == null)
                  const Column(
                    children: [
                      CircularProgressIndicator(color: AppColors.gold),
                      SizedBox(height: 16),
                      _SlowHint(),
                    ],
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(err.message, textAlign: TextAlign.center),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                FilledButton.icon(
                                  onPressed: session.restore,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('إعادة المحاولة'),
                                ),
                                if (err.code == ErrorCode.network)
                                  OutlinedButton.icon(
                                    onPressed: showServerSettings,
                                    icon: const Icon(Icons.dns_outlined),
                                    label: const Text('إعدادات السيرفر'),
                                  )
                                else
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      if (await confirmDialog(
                                        title: 'إعادة ضبط التجربة',
                                        message: 'سيتم استبدال البيانات المحلية ببيانات التجربة الأصلية.',
                                        danger: true,
                                      )) {
                                        try {
                                          await session.resetDemo();
                                        } catch (e) {
                                          showError(e);
                                        }
                                      }
                                    },
                                    icon: const Icon(Icons.restart_alt),
                                    label: const Text('إعادة الضبط'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 56, this.onPrimary = false});
  final double size;
  final bool onPrimary;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.04),
      decoration: BoxDecoration(
        gradient: AppColors.goldGradient,
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.35),
            blurRadius: size * 0.4,
            offset: Offset(0, size * 0.1),
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(gradient: AppColors.heroGradient, borderRadius: BorderRadius.circular(size * 0.29)),
        child: ShaderMask(
          shaderCallback: (r) => AppColors.goldGradient.createShader(r),
          child: Icon(Icons.medical_services_rounded, size: size * 0.52, color: Colors.white),
        ),
      ),
    );
  }
}

/// يظهر بعد ثوانٍ إن تأخر السيرفر (السيرفر المجاني ينام ويستيقظ عند أول طلب).
class _SlowHint extends StatefulWidget {
  const _SlowHint();
  @override
  State<_SlowHint> createState() => _SlowHintState();
}

class _SlowHintState extends State<_SlowHint> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _show = true);
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: _show ? 1 : 0,
    duration: const Duration(milliseconds: 400),
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 40),
      child: Text(
        'جارٍ الاتصال بالسيرفر… قد يستغرق ذلك حتى دقيقة في أول فتح.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
      ),
    ),
  );
}
