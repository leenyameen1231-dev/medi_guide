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
    this.patientName,
    this.hasNote = false,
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

  /// اسم فرد العائلة إن كان الحجز له (وإلا فالحجز لصاحب الحساب).
  final String? patientName;

  /// للطبيب المخصص وللمراجع: هل توجد ملاحظات زيارة.
  final bool hasNote;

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
  patientName: j['patient_name'] as String?,
  hasNote: (j['has_note'] as bool?) ?? false,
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

// ───────────── الميزات الجديدة ─────────────

class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.read,
    this.data = const {},
  });
  final String id;
  final String kind; // waitlist | visit_note | cancelled
  final String title;
  final String body;
  final Map<String, Object?> data;
  final DateTime createdAt;
  final bool read;
}

AppNotification notificationFromJson(Map<String, Object?> j) => AppNotification(
  id: j['id'] as String,
  kind: j['kind'] as String,
  title: j['title'] as String,
  body: j['body'] as String,
  data: j['data'] == null ? const {} : _m(j['data']),
  createdAt: DateTime.parse(j['created_at'] as String).toUtc(),
  read: (j['read'] as bool?) ?? false,
);

class WaitlistEntry {
  const WaitlistEntry({
    required this.id,
    required this.staffId,
    required this.serviceId,
    required this.date,
    required this.staffName,
    required this.serviceName,
    required this.notified,
  });
  final String id;
  final String staffId;
  final String serviceId;
  final LocalDate date;
  final String staffName;
  final String serviceName;
  final bool notified;
}

WaitlistEntry waitlistFromJson(Map<String, Object?> j) => WaitlistEntry(
  id: j['id'] as String,
  staffId: j['staff_id'] as String,
  serviceId: j['service_id'] as String,
  date: LocalDate.parse(j['date'] as String),
  staffName: (j['staff_name'] as String?) ?? '—',
  serviceName: (j['service_name'] as String?) ?? '—',
  notified: (j['notified'] as bool?) ?? false,
);

/// ملاحظات الزيارة (السجل الطبي) — يكتبها الطبيب المخصص، ويقرؤها المراجع فقط.
class VisitNote {
  const VisitNote({this.diagnosis, this.prescription, this.advice, this.followUpDays, this.updatedAt});
  final String? diagnosis;
  final String? prescription;
  final String? advice;
  final int? followUpDays;
  final DateTime? updatedAt;

  bool get isEmpty => diagnosis == null && prescription == null && advice == null && followUpDays == null;

  Map<String, Object?> toJson() => {
    'diagnosis': diagnosis,
    'prescription': prescription,
    'advice': advice,
    'followUpDays': followUpDays,
  };
}

VisitNote visitNoteFromJson(Map<String, Object?> j) => VisitNote(
  diagnosis: j['diagnosis'] as String?,
  prescription: j['prescription'] as String?,
  advice: j['advice'] as String?,
  followUpDays: (j['follow_up_days'] as num?)?.toInt(),
  updatedAt: j['updated_at'] == null ? null : DateTime.parse(j['updated_at'] as String).toUtc(),
);

class DoctorProfile {
  const DoctorProfile({
    required this.staff,
    required this.patientsCount,
    required this.hours,
    required this.reviews,
    this.bio,
    this.experienceYears,
    this.languages,
    this.education,
  });
  final StaffSummary staff;
  final String? bio;
  final int? experienceYears;
  final String? languages;
  final String? education;
  final int patientsCount;
  final List<WorkingHours> hours;
  final List<Review> reviews;
}

DoctorProfile doctorProfileFromJson(Map<String, Object?> j) => DoctorProfile(
  staff: staffFromJson(_m(j['staff'])),
  bio: j['bio'] as String?,
  experienceYears: (j['experience_years'] as num?)?.toInt(),
  languages: j['languages'] as String?,
  education: j['education'] as String?,
  patientsCount: (j['patients_count'] as num?)?.toInt() ?? 0,
  hours: _l(j['hours']).map(WorkingHours.fromJson).toList(),
  reviews: _l(j['reviews']).map(reviewFromJson).toList(),
);

class DoctorProfileInput {
  const DoctorProfileInput({this.bio, this.experienceYears, this.languages, this.education});
  final String? bio;
  final int? experienceYears;
  final String? languages;
  final String? education;

  Map<String, Object?> toJson() => {
    'bio': bio,
    'experienceYears': experienceYears,
    'languages': languages,
    'education': education,
  };
}

class FamilyMember {
  const FamilyMember({required this.id, required this.fullName, required this.relation, this.birthYear});
  final String id;
  final String fullName;
  final String relation;
  final int? birthYear;
}

FamilyMember familyFromJson(Map<String, Object?> j) => FamilyMember(
  id: j['id'] as String,
  fullName: j['full_name'] as String,
  relation: j['relation'] as String,
  birthYear: (j['birth_year'] as num?)?.toInt(),
);


// ───────────── المحادثة الآمنة ─────────────

class Conversation {
  const Conversation({
    required this.id,
    required this.staffId,
    required this.customerId,
    required this.title,
    required this.subtitle,
    required this.isOpen,
    required this.lastAt,
    required this.unread,
    this.lastMessage,
    this.lastFromMe = false,
  });
  final String id;
  final String staffId;
  final String customerId;

  /// اسم الطرف الآخر (الطبيب للمريض، والمريض للطبيب).
  final String title;
  final String subtitle;
  final bool isOpen;
  final String? lastMessage;
  final DateTime lastAt;
  final bool lastFromMe;
  final int unread;
}

Conversation conversationFromJson(Map<String, Object?> j) => Conversation(
  id: j['id'] as String,
  staffId: j['staff_id'] as String,
  customerId: j['customer_id'] as String,
  title: (j['title'] as String?) ?? '—',
  subtitle: (j['subtitle'] as String?) ?? '',
  isOpen: (j['is_open'] as bool?) ?? true,
  lastMessage: j['last_message'] as String?,
  lastAt: DateTime.parse(j['last_at'] as String).toUtc(),
  lastFromMe: (j['last_from_me'] as bool?) ?? false,
  unread: (j['unread'] as num?)?.toInt() ?? 0,
);

class ChatMessage {
  const ChatMessage({required this.id, required this.body, required this.createdAt, required this.fromMe, this.read = false});
  final String id;
  final String body;
  final DateTime createdAt;
  final bool fromMe;
  final bool read;
}

ChatMessage chatMessageFromJson(Map<String, Object?> j) => ChatMessage(
  id: j['id'] as String,
  body: j['body'] as String,
  createdAt: DateTime.parse(j['created_at'] as String).toUtc(),
  fromMe: (j['from_me'] as bool?) ?? false,
  read: (j['read'] as bool?) ?? false,
);
