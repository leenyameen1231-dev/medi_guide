// النماذج المحلية وفق 01-entities.md. اللحظات تحفظ UTC بصيغة ISO-8601.

enum Role { customer, staff, admin }

enum BookingStatus { confirmed, cancelled, completed }

extension RoleX on Role {
  String get label => switch (this) {
    Role.customer => 'مراجع',
    Role.staff => 'طبيب',
    Role.admin => 'مدير',
  };
}

extension BookingStatusX on BookingStatus {
  String get label => switch (this) {
    BookingStatus.confirmed => 'مؤكد',
    BookingStatus.cancelled => 'ملغى',
    BookingStatus.completed => 'مكتمل',
  };

  /// confirmed/completed يحجبان النطاق؛ cancelled يحرره (BR-11).
  bool get blocksSlot => this != BookingStatus.cancelled;
}

DateTime _dt(Object? v) => DateTime.parse(v as String).toUtc();
String _iso(DateTime d) => d.toUtc().toIso8601String();

class DemoAccount {
  const DemoAccount({required this.id, required this.displayName, required this.profileId});
  final String id;
  final String displayName;
  final String profileId;

  Map<String, Object?> toJson() => {'id': id, 'display_name': displayName, 'profile_id': profileId};
  factory DemoAccount.fromJson(Map<String, Object?> j) => DemoAccount(
    id: j['id'] as String,
    displayName: j['display_name'] as String,
    profileId: j['profile_id'] as String,
  );
}

class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    required this.role,
    required this.createdAt,
    this.phone,
    this.email,
  });
  final String id;
  final String fullName;
  final Role role;
  final DateTime createdAt;

  /// بيانات اتصال خاصة — لا تظهر للموظفين (D-12).
  final String? phone;
  final String? email;

  Profile copyWith({String? fullName}) => Profile(
    id: id,
    fullName: fullName ?? this.fullName,
    role: role,
    createdAt: createdAt,
    phone: phone,
    email: email,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'full_name': fullName,
    'role': role.name,
    'created_at': _iso(createdAt),
    'phone': phone,
    'email': email,
  };
  factory Profile.fromJson(Map<String, Object?> j) => Profile(
    id: j['id'] as String,
    fullName: j['full_name'] as String,
    role: Role.values.byName(j['role'] as String),
    createdAt: _dt(j['created_at']),
    phone: j['phone'] as String?,
    email: j['email'] as String?,
  );
}

/// موقع عيادة الطبيب.
class ClinicLocation {
  const ClinicLocation({required this.name, required this.address, required this.lat, required this.lng});
  final String name;
  final String address;
  final double lat;
  final double lng;

  Map<String, Object?> toJson() => {'name': name, 'address': address, 'lat': lat, 'lng': lng};
  factory ClinicLocation.fromJson(Map<String, Object?> j) => ClinicLocation(
    name: j['name'] as String,
    address: j['address'] as String,
    lat: (j['lat'] as num).toDouble(),
    lng: (j['lng'] as num).toDouble(),
  );
}

class StaffProfile {
  const StaffProfile({
    required this.id,
    required this.userId,
    required this.isActive,
    this.title = '',
    this.specialty = 'general',
    this.clinic,
  });
  final String id;
  final String userId;
  final bool isActive;

  /// الاختصاص المعروض للزبائن.
  final String title;

  /// معرف الاختصاص من دليل الاختصاصات (core/specialties.dart).
  final String specialty;

  /// موقع العيادة — قد يكون غير محدد.
  final ClinicLocation? clinic;

  StaffProfile copyWith({bool? isActive, String? title, String? specialty, ClinicLocation? clinic}) => StaffProfile(
    id: id,
    userId: userId,
    isActive: isActive ?? this.isActive,
    title: title ?? this.title,
    specialty: specialty ?? this.specialty,
    clinic: clinic ?? this.clinic,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'user_id': userId,
    'is_active': isActive,
    'title': title,
    'specialty': specialty,
    'clinic': clinic?.toJson(),
  };
  factory StaffProfile.fromJson(Map<String, Object?> j) => StaffProfile(
    id: j['id'] as String,
    userId: j['user_id'] as String,
    isActive: j['is_active'] as bool,
    title: (j['title'] as String?) ?? '',
    specialty: (j['specialty'] as String?) ?? 'general',
    clinic: j['clinic'] == null ? null : ClinicLocation.fromJson((j['clinic'] as Map).cast<String, Object?>()),
  );
}

class Service {
  const Service({
    required this.id,
    required this.name,
    required this.priceMinor,
    required this.isActive,
    this.description = '',
    this.currencyCode = 'SYP',
  });
  final String id;
  final String name;
  final String description;

  /// السعر بأجزاء المئة (منزلتان عشريتان).
  final int priceMinor;
  final String currencyCode;
  final bool isActive;

  Service copyWith({String? name, String? description, int? priceMinor, bool? isActive}) => Service(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    priceMinor: priceMinor ?? this.priceMinor,
    isActive: isActive ?? this.isActive,
    currencyCode: currencyCode,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'price_minor': priceMinor,
    'currency_code': currencyCode,
    'is_active': isActive,
  };
  factory Service.fromJson(Map<String, Object?> j) => Service(
    id: j['id'] as String,
    name: j['name'] as String,
    description: (j['description'] as String?) ?? '',
    priceMinor: j['price_minor'] as int,
    currencyCode: j['currency_code'] as String,
    isActive: j['is_active'] as bool,
  );
}

class StaffService {
  const StaffService({required this.staffId, required this.serviceId});
  final String staffId;
  final String serviceId;

  Map<String, Object?> toJson() => {'staff_id': staffId, 'service_id': serviceId};
  factory StaffService.fromJson(Map<String, Object?> j) =>
      StaffService(staffId: j['staff_id'] as String, serviceId: j['service_id'] as String);
}

class WorkingHours {
  const WorkingHours({
    required this.id,
    required this.staffId,
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
  });
  final String id;
  final String staffId;

  /// ISO: 1 الاثنين … 7 الأحد.
  final int weekday;

  /// دقائق محلية منذ منتصف الليل.
  final int startMinute;
  final int endMinute;

  Map<String, Object?> toJson() => {
    'id': id,
    'staff_id': staffId,
    'weekday': weekday,
    'start_minute': startMinute,
    'end_minute': endMinute,
  };
  factory WorkingHours.fromJson(Map<String, Object?> j) => WorkingHours(
    id: j['id'] as String,
    staffId: j['staff_id'] as String,
    weekday: j['weekday'] as int,
    startMinute: j['start_minute'] as int,
    endMinute: j['end_minute'] as int,
  );
}

class StaffTimeOff {
  const StaffTimeOff({
    required this.id,
    required this.staffId,
    required this.startsAt,
    required this.endsAt,
    this.reason,
  });
  final String id;
  final String staffId;
  final DateTime startsAt;
  final DateTime endsAt;

  /// سبب داخلي — للمدير فقط.
  final String? reason;

  bool overlaps(DateTime s, DateTime e) => startsAt.isBefore(e) && s.isBefore(endsAt);

  Map<String, Object?> toJson() => {
    'id': id,
    'staff_id': staffId,
    'starts_at': _iso(startsAt),
    'ends_at': _iso(endsAt),
    'reason': reason,
  };
  factory StaffTimeOff.fromJson(Map<String, Object?> j) => StaffTimeOff(
    id: j['id'] as String,
    staffId: j['staff_id'] as String,
    startsAt: _dt(j['starts_at']),
    endsAt: _dt(j['ends_at']),
    reason: j['reason'] as String?,
  );
}

class Booking {
  const Booking({
    required this.id,
    required this.customerId,
    required this.staffId,
    required this.serviceId,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    required this.priceAtBooking,
    required this.currencyAtBooking,
    required this.createdAt,
    this.cancelledBy,
    this.cancelledAt,
    this.cancellationReason,
    this.completedBy,
    this.completedAt,
  });
  final String id;
  final String customerId;
  final String staffId;
  final String serviceId;
  final DateTime startsAt;
  final DateTime endsAt;
  final BookingStatus status;
  final int priceAtBooking;
  final String currencyAtBooking;
  final DateTime createdAt;
  final String? cancelledBy;
  final DateTime? cancelledAt;
  final String? cancellationReason;
  final String? completedBy;
  final DateTime? completedAt;

  bool overlaps(DateTime s, DateTime e) => startsAt.isBefore(e) && s.isBefore(endsAt);

  Booking cancel({required String by, required DateTime at, String? reason}) => Booking(
    id: id,
    customerId: customerId,
    staffId: staffId,
    serviceId: serviceId,
    startsAt: startsAt,
    endsAt: endsAt,
    status: BookingStatus.cancelled,
    priceAtBooking: priceAtBooking,
    currencyAtBooking: currencyAtBooking,
    createdAt: createdAt,
    cancelledBy: by,
    cancelledAt: at,
    cancellationReason: reason,
  );

  Booking complete({required String by, required DateTime at}) => Booking(
    id: id,
    customerId: customerId,
    staffId: staffId,
    serviceId: serviceId,
    startsAt: startsAt,
    endsAt: endsAt,
    status: BookingStatus.completed,
    priceAtBooking: priceAtBooking,
    currencyAtBooking: currencyAtBooking,
    createdAt: createdAt,
    completedBy: by,
    completedAt: at,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'customer_id': customerId,
    'staff_id': staffId,
    'service_id': serviceId,
    'starts_at': _iso(startsAt),
    'ends_at': _iso(endsAt),
    'status': status.name,
    'price_at_booking': priceAtBooking,
    'currency_at_booking': currencyAtBooking,
    'created_at': _iso(createdAt),
    'cancelled_by': cancelledBy,
    'cancelled_at': cancelledAt == null ? null : _iso(cancelledAt!),
    'cancellation_reason': cancellationReason,
    'completed_by': completedBy,
    'completed_at': completedAt == null ? null : _iso(completedAt!),
  };
  factory Booking.fromJson(Map<String, Object?> j) => Booking(
    id: j['id'] as String,
    customerId: j['customer_id'] as String,
    staffId: j['staff_id'] as String,
    serviceId: j['service_id'] as String,
    startsAt: _dt(j['starts_at']),
    endsAt: _dt(j['ends_at']),
    status: BookingStatus.values.byName(j['status'] as String),
    priceAtBooking: j['price_at_booking'] as int,
    currencyAtBooking: j['currency_at_booking'] as String,
    createdAt: _dt(j['created_at']),
    cancelledBy: j['cancelled_by'] as String?,
    cancelledAt: j['cancelled_at'] == null ? null : _dt(j['cancelled_at']),
    cancellationReason: j['cancellation_reason'] as String?,
    completedBy: j['completed_by'] as String?,
    completedAt: j['completed_at'] == null ? null : _dt(j['completed_at']),
  );
}

class ReviewRecord {
  const ReviewRecord({
    required this.id,
    required this.bookingId,
    required this.customerId,
    required this.staffId,
    required this.rating,
    required this.createdAt,
    this.comment,
  });
  final String id;
  final String bookingId;
  final String customerId;
  final String staffId;
  final int rating;
  final String? comment;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'booking_id': bookingId,
    'customer_id': customerId,
    'staff_id': staffId,
    'rating': rating,
    'comment': comment,
    'created_at': _iso(createdAt),
  };
  factory ReviewRecord.fromJson(Map<String, Object?> j) => ReviewRecord(
    id: j['id'] as String,
    bookingId: j['booking_id'] as String,
    customerId: j['customer_id'] as String,
    staffId: j['staff_id'] as String,
    rating: j['rating'] as int,
    comment: j['comment'] as String?,
    createdAt: _dt(j['created_at']),
  );
}

/// قاعدة بيانات التجربة كاملة — تُنسخ وتُعدّل وتُحفظ ذرياً.
class DemoDb {
  DemoDb({
    required this.accounts,
    required this.profiles,
    required this.staff,
    required this.services,
    required this.staffServices,
    required this.workingHours,
    required this.timeOff,
    required this.bookings,
    required this.idCounter,
    List<ReviewRecord>? reviews,
  }) : reviews = reviews ?? [];

  static const int schemaVersion = 3;

  final List<DemoAccount> accounts;
  final List<Profile> profiles;
  final List<StaffProfile> staff;
  final List<Service> services;
  final List<StaffService> staffServices;
  final List<WorkingHours> workingHours;
  final List<StaffTimeOff> timeOff;
  final List<Booking> bookings;
  final List<ReviewRecord> reviews;
  int idCounter;

  String nextId(String prefix) {
    idCounter += 1;
    return '$prefix-${idCounter.toString().padLeft(5, '0')}';
  }

  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'id_counter': idCounter,
    'accounts': accounts.map((e) => e.toJson()).toList(),
    'profiles': profiles.map((e) => e.toJson()).toList(),
    'staff': staff.map((e) => e.toJson()).toList(),
    'services': services.map((e) => e.toJson()).toList(),
    'staff_services': staffServices.map((e) => e.toJson()).toList(),
    'working_hours': workingHours.map((e) => e.toJson()).toList(),
    'time_off': timeOff.map((e) => e.toJson()).toList(),
    'bookings': bookings.map((e) => e.toJson()).toList(),
    'reviews': reviews.map((e) => e.toJson()).toList(),
  };

  factory DemoDb.fromJson(Map<String, Object?> j) {
    List<T> list<T>(String k, T Function(Map<String, Object?>) f) =>
        (j[k] as List).map((e) => f((e as Map).cast<String, Object?>())).toList();
    return DemoDb(
      idCounter: j['id_counter'] as int,
      accounts: list('accounts', DemoAccount.fromJson),
      profiles: list('profiles', Profile.fromJson),
      staff: list('staff', StaffProfile.fromJson),
      services: list('services', Service.fromJson),
      staffServices: list('staff_services', StaffService.fromJson),
      workingHours: list('working_hours', WorkingHours.fromJson),
      timeOff: list('time_off', StaffTimeOff.fromJson),
      bookings: list('bookings', Booking.fromJson),
      reviews: j['reviews'] == null ? [] : list('reviews', ReviewRecord.fromJson),
    );
  }

  DemoDb copy() => DemoDb.fromJson(toJson());
}
