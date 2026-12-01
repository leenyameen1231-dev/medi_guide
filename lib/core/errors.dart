/// رموز أخطاء المصدر (04-booking-flows).
enum ErrorCode {
  authRequired,
  forbidden,
  notFound,
  validation,
  invalidSlot,
  staffUnavailable,
  serviceUnavailable,
  slotTaken,
  cancelWindowPassed,
  invalidState,
  tooEarly,
  conflictFutureBookings,
  persistenceError,
  corruptData,
  responseUnknown,
  network,
}

/// استثناء طبقة البيانات — يترجمه Repository إلى رسالة عربية.
class DataException implements Exception {
  DataException(this.code, [this.detail, this.affected = const []]);
  final ErrorCode code;
  final String? detail;

  /// الحجوزات المتأثرة عند رفض تغيير إداري (D-05).
  final List<Object> affected;

  @override
  String toString() => 'DataException(${code.name}${detail == null ? '' : ': $detail'})';
}

/// فشل جاهز للعرض في الواجهة.
class AppFailure implements Exception {
  AppFailure(this.code, this.message, {this.affected = const []});
  final ErrorCode code;
  final String message;
  final List<Object> affected;

  factory AppFailure.from(DataException e) => AppFailure(e.code, arabicMessage(e), affected: e.affected);

  static AppFailure wrap(Object e) {
    if (e is AppFailure) return e;
    if (e is DataException) return AppFailure.from(e);
    if (e is String) return AppFailure(ErrorCode.validation, e);
    return AppFailure(ErrorCode.persistenceError, 'حدث خطأ غير متوقع. حاول مجدداً.');
  }

  bool get retryable =>
      code == ErrorCode.persistenceError || code == ErrorCode.responseUnknown || code == ErrorCode.network;

  @override
  String toString() => message;
}

String arabicMessage(DataException e) {
  switch (e.code) {
    case ErrorCode.authRequired:
      return e.detail ?? 'يجب تسجيل الدخول أولاً.';
    case ErrorCode.forbidden:
      return 'لا تملك صلاحية تنفيذ هذه العملية.';
    case ErrorCode.notFound:
      return 'العنصر المطلوب غير موجود.';
    case ErrorCode.validation:
      return e.detail ?? 'البيانات المدخلة غير صحيحة.';
    case ErrorCode.invalidSlot:
      return e.detail ?? 'الموعد المختار غير صالح.';
    case ErrorCode.staffUnavailable:
      return e.detail ?? 'الطبيب غير متاح في هذا الموعد.';
    case ErrorCode.serviceUnavailable:
      return e.detail ?? 'الخدمة غير متاحة حالياً.';
    case ErrorCode.slotTaken:
      return 'عذراً، هذا الموعد لم يعد متاحاً. اختر موعداً آخر.';
    case ErrorCode.cancelWindowPassed:
      return 'لا يمكن الإلغاء قبل أقل من ساعتين من الموعد. يرجى التواصل مع إدارة المركز.';
    case ErrorCode.invalidState:
      return e.detail ?? 'لا يمكن تنفيذ العملية على حجز بهذه الحالة.';
    case ErrorCode.tooEarly:
      return e.detail ?? 'لا يمكن إكمال الحجز قبل انتهاء وقته.';
    case ErrorCode.conflictFutureBookings:
      return 'تم رفض التغيير لأنه يؤثر على ${e.affected.length} حجز مؤكد قادم. لم يُحفظ أي تعديل.';
    case ErrorCode.persistenceError:
      return 'تعذر حفظ أو قراءة البيانات المحلية. حاول مجدداً.';
    case ErrorCode.corruptData:
      return 'البيانات المحلية تالفة أو بإصدار غير مدعوم. يمكنك إعادة ضبط التجربة.';
    case ErrorCode.network:
      return e.detail ?? 'تعذر الاتصال بالسيرفر. تأكد من الإنترنت وحاول مجدداً.';
    case ErrorCode.responseUnknown:
      return 'لم يصل رد العملية ولم نعثر على نتيجتها. يمكنك إعادة المحاولة بأمان.';
  }
}
