import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// موقع المريض: من GPS أو من منطقة يختارها.
class UserLocation {
  const UserLocation({required this.lat, required this.lng, required this.label, this.fromGps = false});
  final double lat;
  final double lng;
  final String label;
  final bool fromGps;

  String encode() => '$lat|$lng|${fromGps ? 1 : 0}|$label';

  static UserLocation? decode(String? s) {
    if (s == null) return null;
    final p = s.split('|');
    if (p.length < 4) return null;
    final lat = double.tryParse(p[0]), lng = double.tryParse(p[1]);
    if (lat == null || lng == null) return null;
    return UserLocation(lat: lat, lng: lng, fromGps: p[2] == '1', label: p.sublist(3).join('|'));
  }
}

class Area {
  const Area(this.name, this.lat, this.lng);
  final String name;
  final double lat;
  final double lng;
}

/// مناطق جاهزة للاختيار اليدوي عند رفض إذن الموقع.
const areas = <Area>[
  Area('دمشق — المزة', 33.5030, 36.2520),
  Area('دمشق — المالكي', 33.5235, 36.2830),
  Area('دمشق — أبو رمانة', 33.5180, 36.2870),
  Area('دمشق — الشعلان', 33.5160, 36.2930),
  Area('دمشق — البرامكة', 33.5080, 36.2880),
  Area('دمشق — باب توما', 33.5130, 36.3170),
  Area('دمشق — القصاع', 33.5180, 36.3140),
  Area('دمشق — كفرسوسة', 33.4950, 36.2730),
  Area('دمشق — الميدان', 33.4950, 36.2990),
  Area('دمشق — ركن الدين', 33.5380, 36.3000),
  Area('دمشق — المهاجرين', 33.5300, 36.2780),
  Area('دمشق — مشروع دمر', 33.5310, 36.2240),
  Area('ريف دمشق — جرمانا', 33.4870, 36.3460),
  Area('ريف دمشق — صحنايا', 33.4320, 36.2380),
  Area('ريف دمشق — قدسيا', 33.5400, 36.2000),
];

enum GpsResult { ok, serviceOff, denied, deniedForever, failed }

class LocationService {
  static const _key = 'mawidi.user_location.v1';
  SharedPreferencesAsync? _p;
  SharedPreferencesAsync get _prefs => _p ??= SharedPreferencesAsync();

  Future<UserLocation?> saved() async {
    try {
      return UserLocation.decode(await _prefs.getString(_key));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(UserLocation l) async {
    try {
      await _prefs.setString(_key, l.encode());
    } catch (_) {}
  }

  /// يطلب الإذن ويقرأ موقع الجهاز مرة واحدة.
  Future<(GpsResult, UserLocation?)> fromGps() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return (GpsResult.serviceOff, null);
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied) return (GpsResult.denied, null);
      if (perm == LocationPermission.deniedForever) return (GpsResult.deniedForever, null);
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 15)),
      );
      final loc = UserLocation(lat: pos.latitude, lng: pos.longitude, label: 'موقعي الحالي', fromGps: true);
      await save(loc);
      return (GpsResult.ok, loc);
    } catch (_) {
      return (GpsResult.failed, null);
    }
  }
}

/// المسافة بالكيلومتر بين نقطتين (Haversine).
double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(a)));
}

String distanceText(double km) => km < 1 ? '${(km * 1000).round()} م' : '${km.toStringAsFixed(km < 10 ? 1 : 0)} كم';
