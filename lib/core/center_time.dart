import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// تاريخ تقويمي محلي (دون وقت) بتوقيت المركز.
class LocalDate implements Comparable<LocalDate> {
  const LocalDate(this.year, this.month, this.day);
  final int year;
  final int month;
  final int day;

  factory LocalDate.parse(String s) {
    final p = s.split('-').map(int.parse).toList();
    return LocalDate(p[0], p[1], p[2]);
  }

  /// يوم الأسبوع وفق ISO: 1 الاثنين … 7 الأحد.
  int get weekday => DateTime.utc(year, month, day).weekday;

  /// إضافة أيام تقويمية (وليس 24 ساعة) — D-15.
  LocalDate addDays(int days) {
    final d = DateTime.utc(year, month, day + days);
    return LocalDate(d.year, d.month, d.day);
  }

  int daysUntil(LocalDate o) => DateTime.utc(o.year, o.month, o.day).difference(DateTime.utc(year, month, day)).inDays;

  @override
  int compareTo(LocalDate o) => DateTime.utc(year, month, day).compareTo(DateTime.utc(o.year, o.month, o.day));

  bool isBefore(LocalDate o) => compareTo(o) < 0;
  bool isAfter(LocalDate o) => compareTo(o) > 0;

  @override
  bool operator ==(Object other) =>
      other is LocalDate && other.year == year && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  static String _two(int v) => v.toString().padLeft(2, '0');

  @override
  String toString() => '$year-${_two(month)}-${_two(day)}';
}

/// تحويلات توقيت المركز وفق IANA (D-02). لا توجد إزاحة ثابتة في أي مكان.
class CenterTime {
  CenterTime._(this.location);

  static const String zoneName = 'Asia/Damascus';
  static CenterTime? _instance;

  final tz.Location location;

  static CenterTime get instance {
    final i = _instance;
    if (i != null) return i;
    tzdata.initializeTimeZones();
    return _instance = CenterTime._(tz.getLocation(zoneName));
  }

  /// لحظة UTC → وقت محلي للمركز.
  tz.TZDateTime toLocal(DateTime instant) => tz.TZDateTime.from(instant.toUtc(), location);

  LocalDate localDateOf(DateTime instant) {
    final l = toLocal(instant);
    return LocalDate(l.year, l.month, l.day);
  }

  /// دقائق منذ منتصف الليل المحلي لهذه اللحظة.
  int localMinuteOf(DateTime instant) {
    final l = toLocal(instant);
    return l.hour * 60 + l.minute;
  }

  /// وقت محلي → لحظة UTC. يعيد null إذا كان الوقت المحلي غير موجود
  /// (فجوة انتقال زمني) بدل توليده بصمت (AC-TIME-07).
  DateTime? localToUtc(LocalDate date, int minuteOfDay) {
    final h = minuteOfDay ~/ 60;
    final m = minuteOfDay % 60;
    final t = tz.TZDateTime(location, date.year, date.month, date.day, h, m);
    if (t.year != date.year || t.month != date.month || t.day != date.day || t.hour != h || t.minute != m) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch, isUtc: true);
  }

  /// بداية اليوم المحلي كلحظة UTC (أول دقيقة موجودة في ذلك اليوم).
  DateTime startOfDayUtc(LocalDate date) {
    for (var m = 0; m < 24 * 60; m += 1) {
      final u = localToUtc(date, m);
      if (u != null) return u;
    }
    throw StateError('No valid local time on $date');
  }

  LocalDate today(DateTime nowUtc) => localDateOf(nowUtc);
}

String formatMinute(int minuteOfDay) {
  final h = (minuteOfDay ~/ 60).toString().padLeft(2, '0');
  final m = (minuteOfDay % 60).toString().padLeft(2, '0');
  return '$h:$m';
}

int? parseMinute(String hhmm) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final mi = int.parse(m.group(2)!);
  if (h > 24 || mi > 59 || (h == 24 && mi != 0)) return null;
  return h * 60 + mi;
}

const weekdayNames = {1: 'الاثنين', 2: 'الثلاثاء', 3: 'الأربعاء', 4: 'الخميس', 5: 'الجمعة', 6: 'السبت', 7: 'الأحد'};
