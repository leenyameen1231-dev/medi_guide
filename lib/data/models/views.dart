import '../../core/center_time.dart';
import 'models.dart';

/// معلومات الجلسة الحالية — الدور يأتي من البيانات المحلية لا من مدخل حر.
class SessionInfo {
  const SessionInfo({required this.account, required this.profile, this.staffId});
  final DemoAccount account;
  final Profile profile;
  final String? staffId;
  Role get role => profile.role;
}

/// حساب تجريبي معروض في شاشة الاختيار.
class DemoAccountView {
  const DemoAccountView({required this.accountId, required this.name, required this.role, this.subtitle = ''});
  final String accountId;
  final String name;
  final Role role;
  final String subtitle;
}

/// بيانات الطبيب العامة: الاسم والاختصاص والأهلية فقط.
class StaffSummary {
  const StaffSummary({
    required this.id,
    required this.name,
    required this.title,
    required this.serviceIds,
    this.isActive = true,
    this.specialty = 'general',
    this.clinic,
    this.ratingAvg,
    this.ratingCount = 0,
  });
  final String id;
  final String name;
  final String title;
  final List<String> serviceIds;
  final bool isActive;
  final String specialty;
  final ClinicLocation? clinic;

  /// متوسط تقييمات المراجعين بعد زياراتهم المكتملة (null = لا تقييمات بعد).
  final double? ratingAvg;
  final int ratingCount;
}

/// تقييم مراجع بعد زيارة مكتملة. الاسم الأول فقط للخصوصية.
class Review {
  const Review({
    required this.id,
    required this.bookingId,
    required this.staffId,
    required this.customerName,
    required this.rating,
    required this.createdAt,
    this.comment,
  });
  final String id;
  final String bookingId;
  final String staffId;
  final String customerName;
  final int rating;
  final String? comment;
  final DateTime createdAt;
}

/// المواعيد المتاحة لطبيب في يوم واحد.
class DaySlots {
  const DaySlots(this.date, this.slots);
  final LocalDate date;
  final List<Slot> slots;
}

/// خانة متاحة — دون أي تفاصيل عن حجوزات الآخرين أو الإجازات.
class Slot {
  const Slot(this.startsAt, this.endsAt);
  final DateTime startsAt;
  final DateTime endsAt;
}

/// عرض حجز مع الأسماء. الحقول الخاصة تُملأ حسب الدور فقط.
class BookingView {
  const BookingView({
    required this.booking,
    required this.serviceName,
    required this.staffName,
    this.customerName,
    this.customerPhone,
    this.cancelledByName,
    this.myRating,
  });
  final Booking booking;
  final String serviceName;
  final String staffName;

  /// يظهر للطبيب المخصص وللمدير.
  final String? customerName;

  /// يظهر للمدير فقط (D-12).
  final String? customerPhone;
  final String? cancelledByName;

  /// تقييم المراجع لهذه الزيارة إن وُجد (يظهر للمراجع نفسه فقط).
  final int? myRating;

  String get id => booking.id;
  BookingStatus get status => booking.status;
}

class BookingFilter {
  const BookingFilter({this.staffId, this.date, this.status});
  final String? staffId;
  final DateTime? date; // أي لحظة داخل اليوم المحلي المطلوب
  final BookingStatus? status;
}

class AdminStats {
  const AdminStats({
    required this.byStatus,
    required this.byStaff,
    required this.todayConfirmed,
    required this.upcomingConfirmed,
    required this.activeServices,
    required this.activeStaff,
  });
  final Map<BookingStatus, int> byStatus;
  final Map<String, Map<BookingStatus, int>> byStaff; // اسم الطبيب → الأعداد
  final int todayConfirmed;
  final int upcomingConfirmed;
  final int activeServices;
  final int activeStaff;

  int get total => byStatus.values.fold(0, (a, b) => a + b);
}

class StaffSchedule {
  const StaffSchedule({required this.staff, required this.hours, required this.timeOff});
  final StaffSummary staff;
  final List<WorkingHours> hours;
  final List<StaffTimeOff> timeOff;
}

// ───────────── قراءة ردود السيرفر (نفس أسماء الحقول) ─────────────

Map<String, Object?> _m(Object? o) => (o as Map).cast<String, Object?>();
List<Map<String, Object?>> _l(Object? o) => ((o as List?) ?? const []).map(_m).toList();

SessionInfo sessionFromJson(Map<String, Object?> j) => SessionInfo(
  account: DemoAccount.fromJson(_m(j['account'])),
  profile: Profile.fromJson(_m(j['profile'])),
  staffId: j['staff_id'] as String?,
);

StaffSummary staffFromJson(Map<String, Object?> j) => StaffSummary(
  id: j['id'] as String,
  name: j['name'] as String,
  title: (j['title'] as String?) ?? '',
  isActive: (j['is_active'] as bool?) ?? true,
  specialty: (j['specialty'] as String?) ?? 'general',
  clinic: j['clinic'] == null ? null : ClinicLocation.fromJson(_m(j['clinic'])),
  serviceIds: ((j['service_ids'] as List?) ?? const []).cast<String>(),
  ratingAvg: (j['rating_avg'] as num?)?.toDouble(),
  ratingCount: (j['rating_count'] as num?)?.toInt() ?? 0,
);

Review reviewFromJson(Map<String, Object?> j) => Review(
  id: j['id'] as String,
  bookingId: j['booking_id'] as String,
  staffId: j['staff_id'] as String,
  customerName: (j['customer_name'] as String?) ?? 'مراجع',
  rating: (j['rating'] as num).toInt(),
  comment: j['comment'] as String?,
  createdAt: DateTime.parse(j['created_at'] as String).toUtc(),
);

Slot slotFromJson(Map<String, Object?> j) =>
    Slot(DateTime.parse(j['starts_at'] as String).toUtc(), DateTime.parse(j['ends_at'] as String).toUtc());

DaySlots daySlotsFromJson(Map<String, Object?> j) =>
    DaySlots(LocalDate.parse(j['date'] as String), _l(j['slots']).map(slotFromJson).toList());

BookingView bookingViewFromJson(Map<String, Object?> j) => BookingView(
  booking: Booking.fromJson(_m(j['booking'])),
  serviceName: (j['service_name'] as String?) ?? '—',
  staffName: (j['staff_name'] as String?) ?? '—',
  customerName: j['customer_name'] as String?,
  customerPhone: j['customer_phone'] as String?,
  cancelledByName: j['cancelled_by_name'] as String?,
  myRating: (j['my_rating'] as num?)?.toInt(),
);

Map<BookingStatus, int> _counts(Object? o) {
  final m = _m(o);
  return {for (final s in BookingStatus.values) s: (m[s.name] as num?)?.toInt() ?? 0};
}

AdminStats adminStatsFromJson(Map<String, Object?> j) => AdminStats(
  byStatus: _counts(j['by_status']),
  byStaff: {for (final e in _m(j['by_staff']).entries) e.key: _counts(e.value)},
  todayConfirmed: (j['today_confirmed'] as num).toInt(),
  upcomingConfirmed: (j['upcoming_confirmed'] as num).toInt(),
  activeServices: (j['active_services'] as num).toInt(),
  activeStaff: (j['active_staff'] as num).toInt(),
);

StaffSchedule staffScheduleFromJson(Map<String, Object?> j) => StaffSchedule(
  staff: staffFromJson(_m(j['staff'])),
  hours: _l(j['hours']).map(WorkingHours.fromJson).toList(),
  timeOff: _l(j['time_off']).map(StaffTimeOff.fromJson).toList(),
);
