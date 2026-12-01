import 'package:flutter/material.dart';

/// دليل الاختصاصات. المعرف ثابت ويُرسل لتحليل الأعراض.
class Specialty {
  const Specialty(this.id, this.name, this.icon);
  final String id;
  final String name;
  final IconData icon;
}

const specialties = <Specialty>[
  Specialty('general', 'طب عام وباطنية', Icons.medical_services_rounded),
  Specialty('pediatrics', 'طب الأطفال', Icons.child_care_rounded),
  Specialty('dental', 'طب الأسنان', Icons.mood_rounded),
  Specialty('dermatology', 'الأمراض الجلدية', Icons.spa_rounded),
  Specialty('cardiology', 'أمراض القلب', Icons.monitor_heart_rounded),
  Specialty('ent', 'أنف وأذن وحنجرة', Icons.hearing_rounded),
  Specialty('ophthalmology', 'طب العيون', Icons.visibility_rounded),
  Specialty('orthopedics', 'العظمية والمفاصل', Icons.accessibility_new_rounded),
  Specialty('gynecology', 'النسائية والتوليد', Icons.pregnant_woman_rounded),
  Specialty('neurology', 'الأعصاب', Icons.psychology_rounded),
  Specialty('psychiatry', 'الطب النفسي', Icons.self_improvement_rounded),
  Specialty('urology', 'المسالك البولية', Icons.water_drop_rounded),
  Specialty('gastroenterology', 'الهضمية', Icons.restaurant_rounded),
];

Specialty specialtyById(String id) =>
    specialties.firstWhere((s) => s.id == id, orElse: () => Specialty(id, id, Icons.healing_rounded));
