import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/specialties.dart';
import '../../data/models/views.dart';
import '../catalog/catalog_controller.dart';
import 'doctor_widgets.dart';
import 'location_controller.dart';

/// خريطة العيادات (OpenStreetMap — لا تحتاج مفتاحاً). اضغط على عيادة لترى الطبيب.
class DoctorsMapView extends StatefulWidget {
  const DoctorsMapView({super.key});
  @override
  State<DoctorsMapView> createState() => _DoctorsMapViewState();
}

class _DoctorsMapViewState extends State<DoctorsMapView> {
  final catalog = Get.find<CatalogController>();
  final loc = Get.find<LocationController>();
  StaffSummary? selected;
  String? specialtyFilter;

  static const damascus = LatLng(33.5138, 36.2765);

  @override
  Widget build(BuildContext context) {
    final data = catalog.state.value.data;
    final all = (data?.staff ?? const <StaffSummary>[]).where((s) => s.clinic != null).toList();
    final doctors = all.where((s) => specialtyFilter == null || s.specialty == specialtyFilter).toList();
    final specs = all.map((s) => s.specialty).toSet().toList();
    final user = loc.location.value;

    return Scaffold(
      appBar: AppBar(
        title: const Text('خريطة العيادات'),
        actions: [IconButton(tooltip: 'موقعي', onPressed: loc.choose, icon: const Icon(Icons.my_location_rounded))],
      ),
      body: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: user == null ? damascus : LatLng(user.lat, user.lng),
              initialZoom: 12.5,
              onTap: (_, _) => setState(() => selected = null),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.mawidi.mawidi',
              ),
              MarkerLayer(
                markers: [
                  if (user != null)
                    Marker(
                      point: LatLng(user.lat, user.lng),
                      width: 26,
                      height: 26,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF2F6FD6),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
                        ),
                      ),
                    ),
                  for (final s in doctors)
                    Marker(
                      point: LatLng(s.clinic!.lat, s.clinic!.lng),
                      width: 46,
                      height: 54,
                      alignment: Alignment.topCenter,
                      child: GestureDetector(
                        onTap: () => setState(() => selected = s),
                        child: _Pin(specialty: s.specialty, active: selected?.id == s.id),
                      ),
                    ),
                ],
              ),
              SimpleAttributionWidget(
                source: const Text('OpenStreetMap'),
                onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
              ),
            ],
          ),
          Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [_filterChip('الكل', null), for (final sp in specs) _filterChip(specialtyById(sp).name, sp)],
              ),
            ),
          ),
          if (selected != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: SafeArea(
                child: Obx(
                  () => DoctorCard(
                    staff: selected!,
                    distanceKm: loc.distanceTo(selected!),
                    nextSlot: catalog.nextSlots[selected!.id],
                    slotsLoaded: catalog.slotsLoaded.value,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String? value) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 6),
    child: ChoiceChip(
      label: Text(label),
      selected: specialtyFilter == value,
      onSelected: (_) => setState(() {
        specialtyFilter = value;
        selected = null;
      }),
    ),
  );
}

class _Pin extends StatelessWidget {
  const _Pin({required this.specialty, required this.active});
  final String specialty;
  final bool active;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: active ? 1.2 : 1,
    duration: const Duration(milliseconds: 180),
    child: Column(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: active ? AppColors.goldGradient : AppColors.heroGradient,
            shape: BoxShape.circle,
            border: Border.all(color: active ? Colors.white : AppColors.gold, width: 2),
            boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 3))],
          ),
          child: Icon(
            specialtyById(specialty).icon,
            size: 20,
            color: active ? AppColors.navyDeep : AppColors.goldLight,
          ),
        ),
        Container(width: 3, height: 10, color: active ? AppColors.gold : AppColors.navy),
      ],
    ),
  );
}

void openDoctorsMap() => Get.to(() => const DoctorsMapView());
