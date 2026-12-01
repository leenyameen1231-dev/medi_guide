import '../../data/ai/symptom_ai.dart';
import '../../data/models/views.dart';

class DoctorRecommendation {
  const DoctorRecommendation({
    required this.staff,
    required this.specialtyRank,
    required this.reason,
    this.distanceKm,
    this.nextSlot,
  });
  final StaffSummary staff;

  /// 0 = الاختصاص الأنسب.
  final int specialtyRank;
  final String reason;
  final double? distanceKm;
  final DateTime? nextSlot;
}

/// ترتيب الأطباء: الاختصاص الأنسب أولاً، ثم الأقرب مسافة، ثم أقرب موعد.
/// منطق حتمي على الجهاز — الذكاء الاصطناعي يقترح الاختصاص فقط.
List<DoctorRecommendation> rankDoctors({
  required List<StaffSummary> doctors,
  required List<SpecialtyPick> picks,
  required double? Function(StaffSummary) distance,
  required Map<String, DateTime?> nextSlots,
}) {
  final rank = <String, int>{};
  final reasons = <String, String>{};
  for (var i = 0; i < picks.length; i++) {
    rank.putIfAbsent(picks[i].id, () => i);
    reasons.putIfAbsent(picks[i].id, () => picks[i].reason);
  }
  final list = [
    for (final d in doctors)
      if (d.isActive && rank.containsKey(d.specialty))
        DoctorRecommendation(
          staff: d,
          specialtyRank: rank[d.specialty]!,
          reason: reasons[d.specialty] ?? '',
          distanceKm: distance(d),
          nextSlot: nextSlots[d.id],
        ),
  ];
  int cmpNullable<T extends Comparable<Object>>(T? a, T? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }

  list.sort((a, b) {
    final r = a.specialtyRank.compareTo(b.specialtyRank);
    if (r != 0) return r;
    final hasA = a.nextSlot != null, hasB = b.nextSlot != null;
    if (hasA != hasB) return hasA ? -1 : 1; // من لديه مواعيد متاحة أولاً
    final d = cmpNullable<num>(a.distanceKm, b.distanceKm);
    if (d != 0) return d;
    return cmpNullable<DateTime>(a.nextSlot, b.nextSlot);
  });
  return list;
}
