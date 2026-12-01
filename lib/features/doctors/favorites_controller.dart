import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme.dart';

/// الأطباء المفضلون — محفوظون على الجهاز.
class FavoritesController extends GetxController {
  static const _key = 'mawidi.favorites.v1';
  final ids = <String>{}.obs;
  SharedPreferencesAsync? _p;
  SharedPreferencesAsync get _prefs => _p ??= SharedPreferencesAsync();

  @override
  void onInit() {
    super.onInit();
    () async {
      try {
        ids.addAll(await _prefs.getStringList(_key) ?? const []);
      } catch (_) {}
    }();
  }

  bool isFav(String staffId) => ids.contains(staffId);

  Future<void> toggle(String staffId) async {
    ids.contains(staffId) ? ids.remove(staffId) : ids.add(staffId);
    try {
      await _prefs.setStringList(_key, ids.toList());
    } catch (_) {}
  }
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.staffId, this.size = 22});
  final String staffId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Get.find<FavoritesController>();
    return Obx(() {
      final fav = c.isFav(staffId);
      return IconButton(
        tooltip: fav ? 'إزالة من المفضلة' : 'إضافة للمفضلة',
        visualDensity: VisualDensity.compact,
        onPressed: () => c.toggle(staffId),
        icon: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
          child: Icon(
            fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            key: ValueKey(fav),
            size: size,
            color: fav ? AppColors.gold : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    });
  }
}
