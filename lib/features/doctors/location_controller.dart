import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../data/location/location_service.dart';
import '../../data/models/views.dart';
import '../../shared/widgets.dart';

/// موقع المريض الحالي لحساب أقرب طبيب. يبقى على الجهاز فقط.
class LocationController extends GetxController {
  LocationController(this._service);
  final LocationService _service;

  final location = Rxn<UserLocation>();
  final locating = false.obs;

  @override
  void onInit() {
    super.onInit();
    _service.saved().then((l) => location.value ??= l);
  }

  double? distanceTo(StaffSummary s) {
    final l = location.value, c = s.clinic;
    if (l == null || c == null) return null;
    return distanceKm(l.lat, l.lng, c.lat, c.lng);
  }

  Future<void> useGps() async {
    if (locating.value) return;
    locating.value = true;
    try {
      final (result, loc) = await _service.fromGps();
      if (loc != null) {
        location.value = loc;
        showSuccess('تم تحديد موقعك.');
        return;
      }
      final msg = switch (result) {
        GpsResult.serviceOff => 'خدمة الموقع متوقفة في جهازك. فعّلها أو اختر منطقتك من القائمة.',
        GpsResult.denied || GpsResult.deniedForever => 'لم يُمنح إذن الموقع. اختر منطقتك من القائمة.',
        _ => 'تعذر تحديد الموقع. اختر منطقتك من القائمة.',
      };
      showError(msg);
      await pickArea();
    } finally {
      locating.value = false;
    }
  }

  Future<void> pickArea() async {
    final picked = await Get.bottomSheet<Area>(
      SafeArea(
        child: Container(
          constraints: BoxConstraints(maxHeight: Get.height * 0.7),
          decoration: BoxDecoration(
            color: Get.theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('اختر منطقتك', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              ),
              Expanded(
                child: ListView(
                  children: [
                    for (final a in areas)
                      ListTile(
                        leading: const Icon(Icons.place_outlined),
                        title: Text(a.name),
                        onTap: () => Get.back(result: a),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      isScrollControlled: true,
    );
    if (picked == null) return;
    final loc = UserLocation(lat: picked.lat, lng: picked.lng, label: picked.name);
    location.value = loc;
    await _service.save(loc);
  }

  /// يعرض خيارَي GPS أو اختيار المنطقة.
  Future<void> choose() async {
    final useGpsChoice = await Get.bottomSheet<bool>(
      SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: Get.theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'حدد موقعك لنقترح الأطباء الأقرب',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.my_location_rounded),
                title: const Text('استخدام موقعي الحالي (GPS)'),
                subtitle: const Text('يبقى الموقع على جهازك فقط'),
                onTap: () => Get.back(result: true),
              ),
              ListTile(
                leading: const Icon(Icons.map_outlined),
                title: const Text('اختيار المنطقة من قائمة'),
                onTap: () => Get.back(result: false),
              ),
            ],
          ),
        ),
      ),
    );
    if (useGpsChoice == null) return;
    useGpsChoice ? await useGps() : await pickArea();
  }
}

/// شريط صغير يعرض الموقع الحالي مع زر التغيير.
class LocationBar extends StatelessWidget {
  const LocationBar({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<LocationController>();
    final cs = Theme.of(context).colorScheme;
    return Obx(() {
      final l = c.location.value;
      return Material(
        color: cs.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: c.choose,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(l?.fromGps == true ? Icons.my_location_rounded : Icons.place_rounded, size: 20, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l == null ? 'حدد موقعك لعرض الأطباء الأقرب إليك' : 'موقعك: ${l.label}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (c.locating.value)
                  const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  Text(
                    l == null ? 'تحديد' : 'تغيير',
                    style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
