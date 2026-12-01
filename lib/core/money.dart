/// الأموال تحفظ كعدد صحيح بأجزاء المئة (منزلتان عشريتان) دون أخطاء الكسور العائمة.
class Money {
  const Money(this.minor, [this.currency = 'SYP']);
  final int minor;
  final String currency;

  static const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';

  /// يحلل نصاً مثل "50000" أو "1250.5" بدقة منزلتين دون double.
  static int? parseMinor(String input) {
    final b = StringBuffer();
    for (final ch in input.trim().split('')) {
      final i = _arabicDigits.indexOf(ch);
      if (ch == ',' || ch == '٬') continue;
      b.write(i >= 0 ? '$i' : (ch == '٫' ? '.' : ch));
    }
    final m = RegExp(r'^(\d{1,12})(?:\.(\d{1,2}))?$').firstMatch(b.toString());
    if (m == null) return null;
    final whole = int.parse(m.group(1)!);
    final frac = (m.group(2) ?? '').padRight(2, '0');
    return whole * 100 + int.parse(frac);
  }

  static String minorToInput(int minor) {
    final w = minor ~/ 100;
    final f = minor % 100;
    return f == 0 ? '$w' : '$w.${f.toString().padLeft(2, '0')}';
  }

  String get amountText {
    final whole = minor ~/ 100;
    final frac = minor % 100;
    final w = whole.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return frac == 0 ? w : '$w.${frac.toString().padLeft(2, '0')}';
  }

  String get display => '$amountText ل.س';

  @override
  String toString() => '$amountText $currency';
}
