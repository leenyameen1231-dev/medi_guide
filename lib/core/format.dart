import 'center_time.dart';

/// أسماء الأشهر الميلادية بالتسمية الشامية (D-16: تقويم ميلادي).
const _months = [
  'كانون الثاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين الثاني',
  'كانون الأول',
];

const _shortDays = {1: 'اثنين', 2: 'ثلاثاء', 3: 'أربعاء', 4: 'خميس', 5: 'جمعة', 6: 'سبت', 7: 'أحد'};

CenterTime get _t => CenterTime.instance;

String monthName(int m) => _months[m - 1];
String shortDay(int weekday) => _shortDays[weekday]!;

/// "الخميس 3 كانون الأول 2026"
String dateLong(LocalDate d) => '${weekdayNames[d.weekday]} ${d.day} ${monthName(d.month)} ${d.year}';

/// "3 كانون الأول"
String dateShort(LocalDate d) => '${d.day} ${monthName(d.month)}';

/// وقت 24 ساعة بتوقيت المركز.
String timeOf(DateTime utc) => formatMinute(_t.localMinuteOf(utc));

LocalDate dateOf(DateTime utc) => _t.localDateOf(utc);

String timeRange(DateTime s, DateTime e) => '${timeOf(s)} – ${timeOf(e)}';

/// "اليوم" / "غداً" / "أمس" أو التاريخ.
String relativeDate(LocalDate d, LocalDate today) {
  final diff = today.daysUntil(d);
  if (diff == 0) return 'اليوم';
  if (diff == 1) return 'غداً';
  if (diff == -1) return 'أمس';
  return dateLong(d);
}

/// "بعد 3 ساعات" / "بعد يومين"
String untilText(DateTime target, DateTime now) {
  final d = target.difference(now);
  if (d.isNegative) return '';
  if (d.inMinutes < 60) return 'بعد ${d.inMinutes} دقيقة';
  if (d.inHours < 24) {
    final h = d.inHours;
    return h == 1 ? 'بعد ساعة' : (h == 2 ? 'بعد ساعتين' : 'بعد $h ساعات');
  }
  final days = d.inDays;
  return days == 1 ? 'بعد يوم' : (days == 2 ? 'بعد يومين' : 'بعد $days أيام');
}

String dateTimeLong(DateTime utc) => '${dateLong(dateOf(utc))} • ${timeOf(utc)}';
