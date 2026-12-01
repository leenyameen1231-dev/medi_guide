import '../../core/center_time.dart';
import '../models/models.dart';
import '../models/views.dart';

/// قواعد الوقت الصافية (04 — التوافر). لا حالة ولا تخزين.
class SlotEngine {
  SlotEngine(this.time);
  final CenterTime time;

  static const slotMinutes = 30;
  static const slotDuration = Duration(minutes: slotMinutes);

  /// فترات الدوام لموظف في يوم أسبوع، مرتبة.
  List<WorkingHours> periodsFor(Iterable<WorkingHours> hours, String staffId, int weekday) {
    final list = hours.where((h) => h.staffId == staffId && h.weekday == weekday).toList()
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    return list;
  }

  /// شبكة الخانات (D-11): كل 30 دقيقة من بداية كل فترة، والخانة كاملة داخل الفترة.
  /// الأوقات المحلية غير الموجودة تُتخطى ولا تتكرر (AC-TIME-07).
  List<Slot> grid(Iterable<WorkingHours> hours, String staffId, LocalDate date) {
    final result = <Slot>[];
    final seen = <int>{};
    for (final p in periodsFor(hours, staffId, date.weekday)) {
      for (var m = p.startMinute; m + slotMinutes <= p.endMinute; m += slotMinutes) {
        final start = time.localToUtc(date, m);
        if (start == null) continue; // وقت محلي غير موجود
        final end = start.add(slotDuration);
        // النهاية الفعلية يجب ألا تتجاوز نهاية الفترة محلياً (حواف الانتقال الزمني)
        final endDate = time.localDateOf(end);
        final endMin = time.localMinuteOf(end);
        final within = endDate == date
            ? endMin <= p.endMinute && endMin > m
            : (p.endMinute == 1440 && endDate == date.addDays(1) && endMin == 0);
        if (!within) continue;
        if (seen.add(start.millisecondsSinceEpoch)) result.add(Slot(start, end));
      }
    }
    result.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return result;
  }

  /// الحد الحصري لأفق الحجز: بداية اليوم الحادي والثلاثين التالي محلياً (D-15).
  DateTime horizonEnd(DateTime nowUtc) => time.startOfDayUtc(time.today(nowUtc).addDays(31));

  LocalDate lastBookableDate(DateTime nowUtc) => time.today(nowUtc).addDays(30);

  bool isOnGrid(Iterable<WorkingHours> hours, String staffId, DateTime startsAt) {
    final date = time.localDateOf(startsAt);
    return grid(hours, staffId, date).any((s) => s.startsAt.isAtSameMomentAs(startsAt));
  }

  /// الخانات المتاحة فعلياً.
  List<Slot> available({
    required DemoDb db,
    required String staffId,
    required LocalDate date,
    required DateTime nowUtc,
  }) {
    final horizon = horizonEnd(nowUtc);
    final offs = db.timeOff.where((t) => t.staffId == staffId).toList();
    final busy = db.bookings.where((b) => b.staffId == staffId && b.status.blocksSlot).toList();
    return grid(db.workingHours, staffId, date).where((s) {
      if (!s.startsAt.isAfter(nowUtc)) return false;
      if (!s.startsAt.isBefore(horizon)) return false;
      if (offs.any((t) => t.overlaps(s.startsAt, s.endsAt))) return false;
      if (busy.any((b) => b.overlaps(s.startsAt, s.endsAt))) return false;
      return true;
    }).toList();
  }

  /// فحص تداخل فترات الدوام (D-13): التجاور مسموح.
  static bool periodsOverlap(int s1, int e1, int s2, int e2) => s1 < e2 && s2 < e1;
}
