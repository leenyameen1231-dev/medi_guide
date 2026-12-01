import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/models.dart';

/// هوية «Med Guide» الفاخرة: كحلي عميق مع ذهبي هادئ وخلفية عاجية.
class AppColors {
  static const navy = Color(0xFF0B1F3A);
  static const navyMid = Color(0xFF163A63);
  static const navyDeep = Color(0xFF060F1E);
  static const gold = Color(0xFFC9A24D);
  static const goldLight = Color(0xFFE9D39A);
  static const goldDeep = Color(0xFF9C7A2C);
  static const ivory = Color(0xFFF6F3EC);

  static const confirmed = Color(0xFF2F6FD6);
  static const completed = Color(0xFF2E8B57);
  static const cancelled = Color(0xFFC0392B);

  static Color status(BookingStatus s) => switch (s) {
    BookingStatus.confirmed => confirmed,
    BookingStatus.completed => completed,
    BookingStatus.cancelled => cancelled,
  };

  static Color role(Role r) => switch (r) {
    Role.customer => navyMid,
    Role.staff => const Color(0xFF1F7A74),
    Role.admin => goldDeep,
  };

  /// تدرج البطاقات الرئيسية.
  static const heroGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [navyMid, navy, navyDeep],
  );

  static const goldGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [goldLight, gold, goldDeep],
  );
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = dark
      ? const ColorScheme.dark(
          primary: AppColors.gold,
          onPrimary: Color(0xFF1B1405),
          primaryContainer: Color(0xFF2B2412),
          onPrimaryContainer: AppColors.goldLight,
          secondary: Color(0xFF8DB3EA),
          onSecondary: AppColors.navyDeep,
          secondaryContainer: Color(0xFF1A2C45),
          onSecondaryContainer: Color(0xFFD5E3F8),
          surface: Color(0xFF0E1A2C),
          onSurface: Color(0xFFEDEAE2),
          onSurfaceVariant: Color(0xFFA9B3C2),
          surfaceContainerLowest: Color(0xFF101E33),
          surfaceContainerLow: Color(0xFF13233A),
          surfaceContainer: Color(0xFF162841),
          surfaceContainerHigh: Color(0xFF1B2F4B),
          surfaceContainerHighest: Color(0xFF223857),
          outline: Color(0xFF5D6B80),
          outlineVariant: Color(0xFF26364E),
          error: Color(0xFFFF8A80),
        )
      : const ColorScheme.light(
          primary: AppColors.navy,
          onPrimary: Colors.white,
          primaryContainer: Color(0xFFE2E8F2),
          onPrimaryContainer: AppColors.navy,
          secondary: AppColors.goldDeep,
          onSecondary: Colors.white,
          secondaryContainer: Color(0xFFF4EAD0),
          onSecondaryContainer: Color(0xFF4A3A10),
          surface: Colors.white,
          onSurface: Color(0xFF14202F),
          onSurfaceVariant: Color(0xFF5E6673),
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Color(0xFFFBFAF6),
          surfaceContainer: Color(0xFFF3F0E8),
          surfaceContainerHigh: Color(0xFFEDE9DF),
          surfaceContainerHighest: Color(0xFFE7E2D6),
          outline: Color(0xFF9A9384),
          outlineVariant: Color(0xFFE7E1D3),
          error: Color(0xFFB3261E),
        );
  final bg = dark ? const Color(0xFF07111F) : AppColors.ivory;
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b, fontFamily: 'Tajawal');
  final text = base.textTheme.apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);
  return base.copyWith(
    scaffoldBackgroundColor: bg,
    textTheme: text.copyWith(
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 0),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: text.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        color: scheme.onSurface,
        fontFamily: 'Tajawal',
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLowest,
      shadowColor: Colors.black.withValues(alpha: 0.06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: dark ? 0.9 : 0.8)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF13233A) : Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.gold, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, fontFamily: 'Tajawal'),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        side: BorderSide(color: scheme.outline.withValues(alpha: 0.5)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'Tajawal'),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'Tajawal'),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: scheme.outlineVariant),
      labelStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w600),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 70,
      elevation: 0,
      backgroundColor: dark ? const Color(0xFF0B1628) : Colors.white,
      indicatorColor: dark ? const Color(0xFF2B2412) : const Color(0xFFF1E6C8),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 12.5,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: dark ? const Color(0xFF0B1628) : Colors.white,
      indicatorColor: dark ? const Color(0xFF2B2412) : const Color(0xFFF1E6C8),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: scheme.surface, surfaceTintColor: Colors.transparent),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}

/// المظهر: تلقائي / فاتح / داكن — محفوظ على الجهاز.
class ThemeController extends GetxController {
  static const _key = 'mawidi.theme_mode.v1';
  final mode = ThemeMode.system.obs;
  SharedPreferencesAsync? _p;
  SharedPreferencesAsync get _prefs => _p ??= SharedPreferencesAsync();

  @override
  void onInit() {
    super.onInit();
    () async {
      try {
        final v = await _prefs.getString(_key);
        mode.value = ThemeMode.values.asNameMap()[v] ?? ThemeMode.system;
        Get.changeThemeMode(mode.value);
      } catch (_) {}
    }();
  }

  Future<void> set(ThemeMode m) async {
    mode.value = m;
    Get.changeThemeMode(m);
    try {
      await _prefs.setString(_key, m.name);
    } catch (_) {}
  }
}

/// زخرفة ذهبية رفيعة تُستخدم في البطاقات الفاخرة.
class GoldDivider extends StatelessWidget {
  const GoldDivider({super.key, this.width = 48});
  final double width;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: 3,
    decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(2)),
  );
}
