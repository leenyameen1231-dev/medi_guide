import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';

import 'app/di.dart';
import 'app/routes.dart';
import 'app/theme.dart';
import 'core/local_notifications.dart';
import 'data/remote/server_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerDependencies(config: await ServerConfig.load());
  await LocalNotifications.init();
  runApp(const MawidiApp());
}

class MawidiApp extends StatelessWidget {
  const MawidiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Med Guide',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      locale: const Locale('ar'),
      fallbackLocale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // RTL مضمون عبر اللغة العربية، و24 ساعة عبر MediaQuery (D-16).
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      initialRoute: Routes.splash,
      getPages: Routes.pages,
    );
  }
}
