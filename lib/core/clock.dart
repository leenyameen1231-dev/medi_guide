/// ساعة قابلة للحقن (NFR-05). كل اللحظات تعاد بتوقيت UTC.
abstract class Clock {
  DateTime now();
}

/// ساعة الجهاز — مناسبة للتجربة فقط، غير موثوقة للإنتاج.
class SystemClock implements Clock {
  const SystemClock();
  @override
  DateTime now() => DateTime.now().toUtc();
}

/// ساعة ثابتة/قابلة للتحريك للاختبارات.
class FixedClock implements Clock {
  FixedClock(DateTime initial) : _now = initial.toUtc();
  DateTime _now;

  set current(DateTime value) => _now = value.toUtc();
  void advance(Duration d) => _now = _now.add(d);

  @override
  DateTime now() => _now;
}
