import 'dart:async';
import 'dart:convert';

import '../../core/center_time.dart';
import '../../core/clock.dart';
import '../../core/errors.dart';
import '../models/models.dart';
import '../models/views.dart';
import '../storage/storage.dart';
import 'data_source.dart';
import 'seed.dart';
import 'slot_engine.dart';

typedef SeedBuilder = DemoDb Function(DateTime nowUtc, CenterTime time);

/// قفل بسيط يسلسل العمليات داخل نفس المثيل (BR-05، NFR-04).
class _Mutex {
  Future<void> _tail = Future.value();

  Future<T> run<T>(Future<T> Function() body) {
    final completer = Completer<void>();
    final prev = _tail;
    _tail = completer.future;
    return prev.then((_) => body()).whenComplete(completer.complete);
  }
}

/// المصدر المحلي الوهمي: يطبق كل قواعد العمل والصلاحيات ويحفظ ذرياً.
///
/// كل عملية: (1) قفل، (2) فحص الجلسة والدور، (3) تعديل نسخة،
/// (4) حفظ، (5) تبديل الحالة فقط بعد نجاح الحفظ.
class LocalFakeDataSource implements DataSource {
  LocalFakeDataSource({
    required this.store,
    required this.clock,
    FaultInjector? faults,
    SeedBuilder? seed,
    CenterTime? time,
  }) : faults = faults ?? FaultInjector(),
       time = time ?? CenterTime.instance,
       _seed = seed ?? buildSeed {
    engine = SlotEngine(this.time);
  }

  static const dbKey = 'mawidi.db.v1';
  static const sessionKey = 'mawidi.session.v1';

  final KeyValueStore store;
  final Clock clock;
  final FaultInjector faults;
  final CenterTime time;
  final SeedBuilder _seed;
  late final SlotEngine engine;

  final _mutex = _Mutex();
  DemoDb? _db;
  String? _sessionAccountId;
  bool _sessionLoaded = false;

  // ───────────────────────── البنية التحتية ─────────────────────────

  Future<DemoDb> _load() async {
    if (_db != null) return _db!;
    String? raw;
    try {
      raw = await store.read(dbKey);
    } catch (e) {
      throw DataException(ErrorCode.persistenceError, 'read: $e');
    }
    if (raw == null) {
      final seeded = _seed(clock.now(), time);
      await _persist(seeded);
      return _db = seeded;
    }
    DemoDb db;
    var migrated = false;
    try {
      final json = (jsonDecode(raw) as Map).cast<String, Object?>();
      if (json['schema_version'] == 1) {
        _migrateV1(json);
        migrated = true;
      }
      if (json['schema_version'] == 2) {
        json['reviews'] ??= <Object?>[]; // v2 → v3: جدول التقييمات
        json['schema_version'] = 3;
        migrated = true;
      }
      if (json['schema_version'] != DemoDb.schemaVersion) {
        throw const FormatException('schema version');
      }
      db = DemoDb.fromJson(json);
    } catch (e) {
      // لا فقد صامت: لا نستبدل البيانات تلقائياً، بل نبلغ ونترك القرار لإعادة الضبط.
      throw DataException(ErrorCode.corruptData, '$e');
    }
    if (migrated) await _persist(db);
    return _db = db;
  }

  /// ترقية v1 → v2: إضافة الاختصاص وموقع العيادة للأطباء دون المساس بأي بيانات أخرى.
  static void _migrateV1(Map<String, Object?> json) {
    for (final raw in json['staff'] as List) {
      final st = raw as Map;
      final d = seedDoctorProfiles[st['id']];
      st['specialty'] ??= d?.specialty ?? 'general';
      st['clinic'] ??= d?.clinic.toJson();
    }
    json['schema_version'] = 2;
  }

  Future<void> _persist(DemoDb db) async {
    if (faults.writeDelay > Duration.zero) await Future<void>.delayed(faults.writeDelay);
    if (faults.failWrites) throw DataException(ErrorCode.persistenceError, 'simulated write failure');
    try {
      await store.write(dbKey, jsonEncode(db.toJson()));
    } catch (e) {
      throw DataException(ErrorCode.persistenceError, 'write: $e');
    }
  }

  Future<void> _loadSession() async {
    if (_sessionLoaded) return;
    try {
      _sessionAccountId = await store.read(sessionKey);
    } catch (e) {
      throw DataException(ErrorCode.persistenceError, 'session read: $e');
    }
    _sessionLoaded = true;
  }

  Future<void> _simulateRead() async {
    if (faults.readDelay > Duration.zero) await Future<void>.delayed(faults.readDelay);
    if (faults.failReads) throw DataException(ErrorCode.persistenceError, 'simulated read failure');
  }

  /// عملية قراءة مسلسلة.
  Future<T> _read<T>(T Function(DemoDb db) body) => _mutex.run(() async {
    await _simulateRead();
    final db = await _load();
    await _loadSession();
    return body(db);
  });

  /// عملية كتابة ذرية: التعديل على نسخة، والحفظ قبل اعتمادها.
  Future<T> _write<T>(T Function(DemoDb draft) mutate) => _mutex.run(() async {
    final current = await _load();
    await _loadSession();
    final draft = current.copy();
    final result = mutate(draft);
    await _persist(draft);
    _db = draft;
    if (faults.loseNextResponse) {
      faults.loseNextResponse = false;
      throw DataException(ErrorCode.responseUnknown);
    }
    return result;
  });

  // ───────────────────────── مساعدات الجلسة والدور ─────────────────────────

  SessionInfo? _session(DemoDb db) {
    final id = _sessionAccountId;
    if (id == null) return null;
    final acc = db.accounts.where((a) => a.id == id).firstOrNull;
    if (acc == null) return null;
    final profile = db.profiles.firstWhere((p) => p.id == acc.profileId);
    final staffId = db.staff.where((s) => s.userId == profile.id).firstOrNull?.id;
    return SessionInfo(account: acc, profile: profile, staffId: staffId);
  }

  SessionInfo _require(DemoDb db, [Set<Role>? roles]) {
    final s = _session(db);
    if (s == null) throw DataException(ErrorCode.authRequired);
    if (roles != null && !roles.contains(s.role)) throw DataException(ErrorCode.forbidden);
    return s;
  }

  SessionInfo _admin(DemoDb db) => _require(db, {Role.admin});

  String _profileName(DemoDb db, String profileId) =>
      db.profiles.where((p) => p.id == profileId).firstOrNull?.fullName ?? '—';

  String _staffName(DemoDb db, String staffId) {
    final st = db.staff.where((s) => s.id == staffId).firstOrNull;
    return st == null ? '—' : _profileName(db, st.userId);
  }

  StaffSummary _staffSummary(DemoDb db, StaffProfile st) => StaffSummary(
    id: st.id,
    name: _profileName(db, st.userId),
    title: st.title,
    isActive: st.isActive,
    specialty: st.specialty,
    clinic: st.clinic,
    serviceIds: db.staffServices.where((l) => l.staffId == st.id).map((l) => l.serviceId).toList(),
    ratingCount: db.reviews.where((r) => r.staffId == st.id).length,
    ratingAvg: () {
      final rs = db.reviews.where((r) => r.staffId == st.id).map((r) => r.rating).toList();
      return rs.isEmpty ? null : (rs.reduce((a, b) => a + b) / rs.length * 10).round() / 10;
    }(),
  );

  /// عرض حجز حسب دور القارئ — تقليل البيانات (D-12، AC-SEC-10).
  BookingView _view(DemoDb db, Booking b, Role viewer) {
    final customer = db.profiles.where((p) => p.id == b.customerId).firstOrNull;
    return BookingView(
      booking: b,
      serviceName: db.services.where((s) => s.id == b.serviceId).firstOrNull?.name ?? '—',
      staffName: _staffName(db, b.staffId),
      customerName: viewer == Role.customer ? null : customer?.fullName,
      customerPhone: viewer == Role.admin ? customer?.phone : null,
      cancelledByName: b.cancelledBy == null ? null : _profileName(db, b.cancelledBy!),
      myRating: viewer == Role.customer ? db.reviews.where((r) => r.bookingId == b.id).firstOrNull?.rating : null,
    );
  }

  bool _isFutureConfirmed(Booking b, DateTime now) => b.status == BookingStatus.confirmed && b.endsAt.isAfter(now);

  Never _conflict(DemoDb db, Iterable<Booking> affected) {
    final list = affected.toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    throw DataException(ErrorCode.conflictFutureBookings, null, list.map((b) => _view(db, b, Role.admin)).toList());
  }

  // ───────────────────────── الحسابات والجلسة ─────────────────────────

  @override
  Future<List<DemoAccountView>> listDemoAccounts() => _read((db) {
    return db.accounts.map((a) {
      final p = db.profiles.firstWhere((x) => x.id == a.profileId);
      final st = db.staff.where((s) => s.userId == p.id).firstOrNull;
      return DemoAccountView(
        accountId: a.id,
        name: p.fullName,
        role: p.role,
        subtitle: st != null ? '${st.title}${st.isActive ? '' : ' • غير نشط'}' : '',
      );
    }).toList();
  });

  @override
  bool get usesRealAccounts => false;

  @override
  Future<SessionInfo> login(String phone, String password) async =>
      throw DataException(ErrorCode.forbidden, 'تسجيل الدخول برقم الموبايل متاح عند الاتصال بالسيرفر فقط.');

  @override
  Future<SessionInfo> register(String fullName, String phone, String password) async =>
      throw DataException(ErrorCode.forbidden, 'إنشاء حساب متاح عند الاتصال بالسيرفر فقط.');

  @override
  Future<SessionInfo?> currentSession() => _read(_session);

  @override
  Future<SessionInfo> selectDemoAccount(String accountId) => _mutex.run(() async {
    final db = await _load();
    if (!db.accounts.any((a) => a.id == accountId)) throw DataException(ErrorCode.notFound);
    try {
      await store.write(sessionKey, accountId);
    } catch (e) {
      throw DataException(ErrorCode.persistenceError, '$e');
    }
    _sessionAccountId = accountId;
    _sessionLoaded = true;
    return _session(db)!;
  });

  @override
  Future<void> signOut() => _mutex.run(() async {
    try {
      await store.remove(sessionKey);
    } catch (e) {
      throw DataException(ErrorCode.persistenceError, '$e');
    }
    _sessionAccountId = null;
    _sessionLoaded = true;
  });

  /// تعديل الاسم فقط — لا يقبل دوراً أو معرفاً (FR-03، AC-SEC-03).
  @override
  Future<Profile> updateMyName(String fullName) => _write((db) {
    final s = _require(db);
    final name = fullName.trim();
    if (name.isEmpty) throw DataException(ErrorCode.validation, 'الاسم لا يمكن أن يكون فارغاً.');
    if (name.length > 60) throw DataException(ErrorCode.validation, 'الاسم طويل جداً.');
    final i = db.profiles.indexWhere((p) => p.id == s.profile.id);
    final updated = db.profiles[i].copyWith(fullName: name);
    db.profiles[i] = updated;
    return updated;
  });

  /// إعادة ضبط صريحة: seed جديد ومسح الجلسة (D-09).
  @override
  Future<void> resetDemoData() => _mutex.run(() async {
    final seeded = _seed(clock.now(), time);
    await _persist(seeded);
    try {
      await store.remove(sessionKey);
    } catch (e) {
      throw DataException(ErrorCode.persistenceError, '$e');
    }
    _db = seeded;
    _sessionAccountId = null;
    _sessionLoaded = true;
  });

  // ───────────────────────── الكتالوج ─────────────────────────

  /// الزائر والزبون والموظف يرون النشط فقط؛ المدير يرى الجميع (AC-SRV-01).
  @override
  Future<List<Service>> listServices() => _read((db) {
    final isAdmin = _session(db)?.role == Role.admin;
    return db.services.where((s) => isAdmin || s.isActive).toList();
  });

  /// الأطباء النشطون المؤهلون لخدمة نشطة (AC-SRV-02).
  @override
  Future<List<StaffSummary>> listEligibleStaff(String serviceId) => _read((db) {
    final service = db.services.where((s) => s.id == serviceId).firstOrNull;
    if (service == null || !service.isActive) return <StaffSummary>[];
    final ids = db.staffServices.where((l) => l.serviceId == serviceId).map((l) => l.staffId).toSet();
    return db.staff.where((s) => s.isActive && ids.contains(s.id)).map((s) => _staffSummary(db, s)).toList();
  });

  /// قائمة الأطباء العامة (النشطون فقط، والمدير يرى الجميع).
  @override
  Future<List<StaffSummary>> listStaff() => _read((db) {
    final isAdmin = _session(db)?.role == Role.admin;
    return db.staff.where((s) => isAdmin || s.isActive).map((s) => _staffSummary(db, s)).toList();
  });

  // ───────────────────────── التوافر والحجز ─────────────────────────

  /// المواعيد المتاحة لطبيب نشط على أيام الأفق (اليوم + 30 يوماً).
  /// لا تكشف شيئاً عن حجوزات الآخرين أو أسباب الغياب.
  @override
  Future<List<DaySlots>> getStaffAvailability(String staffId, {int days = 31}) => _read((db) {
    final st = db.staff.where((s) => s.id == staffId).firstOrNull;
    if (st == null || !st.isActive) throw DataException(ErrorCode.staffUnavailable);
    final now = clock.now();
    final today = time.today(now);
    final count = days.clamp(1, 31);
    return [
      for (var i = 0; i < count; i++)
        DaySlots(today.addDays(i), engine.available(db: db, staffId: staffId, date: today.addDays(i), nowUtc: now)),
    ];
  });

  @override
  Future<List<Slot>> getAvailableSlots({required String serviceId, required String staffId, required LocalDate date}) =>
      _read((db) {
        final service = db.services.where((s) => s.id == serviceId).firstOrNull;
        if (service == null || !service.isActive) throw DataException(ErrorCode.serviceUnavailable);
        final st = db.staff.where((s) => s.id == staffId).firstOrNull;
        if (st == null || !st.isActive) throw DataException(ErrorCode.staffUnavailable);
        if (!db.staffServices.any((l) => l.staffId == staffId && l.serviceId == serviceId)) {
          throw DataException(ErrorCode.staffUnavailable, 'الطبيب لا يقدم هذه الخدمة.');
        }
        return engine.available(db: db, staffId: staffId, date: date, nowUtc: clock.now());
      });

  /// يقبل الخدمة والطبيب والبداية فقط. المالك والنهاية والسعر والعملة والحالة
  /// تُشتق هنا (FR-13، AC-SEC-04/05).
  @override
  Future<Booking> createBooking({
    required String serviceId,
    required String staffId,
    required DateTime startsAt,
    String? dependentId,
  }) => _write((db) {
    final s = _require(db);
    if (s.role != Role.customer) {
      throw DataException(ErrorCode.forbidden, 'الحجز متاح للمراجعين لأنفسهم فقط.');
    }
    final start = startsAt.toUtc();
    final now = clock.now();

    final service = db.services.where((x) => x.id == serviceId).firstOrNull;
    if (service == null || !service.isActive) throw DataException(ErrorCode.serviceUnavailable);
    final st = db.staff.where((x) => x.id == staffId).firstOrNull;
    if (st == null || !st.isActive) throw DataException(ErrorCode.staffUnavailable);
    if (!db.staffServices.any((l) => l.staffId == staffId && l.serviceId == serviceId)) {
      throw DataException(ErrorCode.staffUnavailable, 'الطبيب المختار لا يقدم هذه الخدمة.');
    }
    if (!start.isAfter(now)) {
      throw DataException(ErrorCode.invalidSlot, 'لا يمكن الحجز في وقت حالي أو ماضٍ.');
    }
    if (!start.isBefore(engine.horizonEnd(now))) {
      throw DataException(ErrorCode.invalidSlot, 'الحجز متاح حتى نهاية اليوم الثلاثين القادم فقط.');
    }
    if (!engine.isOnGrid(db.workingHours, staffId, start)) {
      throw DataException(ErrorCode.invalidSlot, 'الموعد خارج دوام الطبيب أو لا يطابق شبكة المواعيد.');
    }
    final end = start.add(SlotEngine.slotDuration);
    if (db.timeOff.any((t) => t.staffId == staffId && t.overlaps(start, end))) {
      throw DataException(ErrorCode.staffUnavailable, 'الطبيب غير متاح في هذا الوقت.');
    }
    if (db.bookings.any((b) => b.staffId == staffId && b.status.blocksSlot && b.overlaps(start, end))) {
      throw DataException(ErrorCode.slotTaken);
    }
    final booking = Booking(
      id: db.nextId('bk'),
      customerId: s.profile.id,
      staffId: staffId,
      serviceId: serviceId,
      startsAt: start,
      endsAt: end,
      status: BookingStatus.confirmed,
      priceAtBooking: service.priceMinor,
      currencyAtBooking: service.currencyCode,
      createdAt: now,
    );
    db.bookings.add(booking);
    return booking;
  });

  /// بحث في حجوزات صاحب الجلسة عن حجز مطابق — لاستعادة فقد الرد (FR-25).
  @override
  Future<Booking?> findMyBooking({required String serviceId, required String staffId, required DateTime startsAt}) =>
      _read((db) {
        final s = _require(db, {Role.customer});
        return db.bookings
            .where(
              (b) =>
                  b.customerId == s.profile.id &&
                  b.serviceId == serviceId &&
                  b.staffId == staffId &&
                  b.startsAt.isAtSameMomentAs(startsAt.toUtc()) &&
                  b.status == BookingStatus.confirmed,
            )
            .firstOrNull;
      });

  /// حجوزات الزبون فقط (BR-12).
  @override
  Future<List<BookingView>> listMyBookings() => _read((db) {
    final s = _require(db, {Role.customer});
    return db.bookings.where((b) => b.customerId == s.profile.id).map((b) => _view(db, b, Role.customer)).toList()
      ..sort((a, b) => b.booking.startsAt.compareTo(a.booking.startsAt));
  });

  /// الطبيب يرى المخصص له فقط مع اسم الزبون دون بيانات الاتصال (FR-18).
  @override
  Future<List<BookingView>> listStaffBookings() => _read((db) {
    final s = _require(db, {Role.staff});
    return db.bookings.where((b) => b.staffId == s.staffId).map((b) => _view(db, b, Role.staff)).toList()
      ..sort((a, b) => a.booking.startsAt.compareTo(b.booking.startsAt));
  });

  /// المدير يرى الكل مع الفلترة (FR-20).
  @override
  Future<List<BookingView>> listAllBookings([BookingFilter filter = const BookingFilter()]) => _read((db) {
    _admin(db);
    final day = filter.date == null ? null : time.localDateOf(filter.date!);
    return db.bookings
        .where(
          (b) =>
              (filter.staffId == null || b.staffId == filter.staffId) &&
              (filter.status == null || b.status == filter.status) &&
              (day == null || time.localDateOf(b.startsAt) == day),
        )
        .map((b) => _view(db, b, Role.admin))
        .toList()
      ..sort((a, b) => a.booking.startsAt.compareTo(b.booking.startsAt));
  });

  /// إلغاء: المالك قبل ساعتين على الأقل، أو المدير قبل البداية بسبب إلزامي (FR-17، D-04).
  @override
  Future<Booking> cancelBooking(String bookingId, {String? reason}) => _write((db) {
    final s = _require(db);
    final i = db.bookings.indexWhere((b) => b.id == bookingId);
    if (i < 0) throw DataException(ErrorCode.notFound);
    final b = db.bookings[i];
    final now = clock.now();
    final r = reason?.trim();

    switch (s.role) {
      case Role.customer:
        if (b.customerId != s.profile.id) throw DataException(ErrorCode.forbidden);
        if (b.status != BookingStatus.confirmed) {
          throw DataException(ErrorCode.invalidState, 'هذا الحجز ${b.status.label} ولا يمكن إلغاؤه.');
        }
        if (b.startsAt.isBefore(now.add(const Duration(hours: 2)))) {
          throw DataException(ErrorCode.cancelWindowPassed);
        }
      case Role.admin:
        if (b.status != BookingStatus.confirmed) {
          throw DataException(ErrorCode.invalidState, 'هذا الحجز ${b.status.label} ولا يمكن إلغاؤه.');
        }
        if (!now.isBefore(b.startsAt)) {
          throw DataException(ErrorCode.invalidState, 'لا يمكن إلغاء موعد بدأ أو انتهى.');
        }
        if (r == null || r.isEmpty) {
          throw DataException(ErrorCode.validation, 'سبب الإلغاء إلزامي للمدير.');
        }
      case Role.staff:
        throw DataException(ErrorCode.forbidden);
    }
    final updated = b.cancel(by: s.profile.id, at: now, reason: (r == null || r.isEmpty) ? null : r);
    db.bookings[i] = updated;
    return updated;
  });

  /// إكمال: الطبيب المخصص أو المدير عند النهاية أو بعدها (FR-19، D-10).
  @override
  Future<Booking> completeBooking(String bookingId) => _write((db) {
    final s = _require(db, {Role.staff, Role.admin});
    final i = db.bookings.indexWhere((b) => b.id == bookingId);
    if (i < 0) throw DataException(ErrorCode.notFound);
    final b = db.bookings[i];
    if (s.role == Role.staff && b.staffId != s.staffId) throw DataException(ErrorCode.forbidden);
    if (b.status != BookingStatus.confirmed) {
      throw DataException(ErrorCode.invalidState, 'هذا الحجز ${b.status.label} بالفعل.');
    }
    final now = clock.now();
    if (now.isBefore(b.endsAt)) throw DataException(ErrorCode.tooEarly);
    final updated = b.complete(by: s.profile.id, at: now);
    db.bookings[i] = updated;
    return updated;
  });

  // ───────── ميزات تحتاج السيرفر المشترك (تعمل بحد أدنى محلياً) ─────────

  static DataException _needsServer() =>
      DataException(ErrorCode.forbidden, 'هذه الميزة متاحة عند الاتصال بالسيرفر المشترك.');

  @override
  Future<List<AppNotification>> listNotifications() async => const [];

  @override
  Future<void> markNotificationsRead() async {}

  @override
  Future<WaitlistEntry> joinWaitlist(String staffId, String serviceId, LocalDate date) async => throw _needsServer();

  @override
  Future<List<WaitlistEntry>> listMyWaitlist() async => const [];

  @override
  Future<void> leaveWaitlist(String id) async {}

  @override
  Future<VisitNote?> getVisitNote(String bookingId) async => null;

  @override
  Future<VisitNote> saveVisitNote(String bookingId, VisitNote note) async => throw _needsServer();

  @override
  Future<DoctorProfile> getDoctorProfile(String staffId) => _read((db) {
    final st = db.staff.where((s) => s.id == staffId && s.isActive).firstOrNull;
    if (st == null) throw DataException(ErrorCode.staffUnavailable);
    final reviews =
        (db.reviews.where((r) => r.staffId == staffId).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
            .take(3)
            .map((r) => _reviewView(db, r))
            .toList();
    return DoctorProfile(
      staff: _staffSummary(db, st),
      patientsCount: db.bookings
          .where((b) => b.staffId == staffId && b.status == BookingStatus.completed)
          .map((b) => b.customerId)
          .toSet()
          .length,
      hours: db.workingHours.where((h) => h.staffId == staffId).toList()
        ..sort(
          (a, b) => a.weekday != b.weekday ? a.weekday.compareTo(b.weekday) : a.startMinute.compareTo(b.startMinute),
        ),
      reviews: reviews,
    );
  });

  @override
  Future<DoctorProfile> adminUpdateDoctorProfile(String staffId, DoctorProfileInput input) async =>
      throw _needsServer();

  @override
  Future<DoctorProfile> updateMyDoctorProfile(DoctorProfileInput input) async => throw _needsServer();

  @override
  Future<List<FamilyMember>> listFamily() async => const [];

  @override
  Future<FamilyMember> addFamilyMember(String fullName, String relation, int? birthYear) async => throw _needsServer();

  @override
  Future<void> removeFamilyMember(String id) async {}

  @override
  Future<List<Conversation>> listConversations() async => const [];

  @override
  Future<Conversation> openConversation(String staffId) async => throw _needsServer();

  @override
  Future<List<ChatMessage>> listMessages(String conversationId, {DateTime? after}) async => const [];

  @override
  Future<ChatMessage> sendMessage(String conversationId, String body) async => throw _needsServer();

  @override
  Future<void> markConversationRead(String conversationId) async {}

  @override
  Future<Conversation> setConversationOpen(String conversationId, bool open) async => throw _needsServer();

  // ───────────────────────── التقييمات ─────────────────────────

  Review _reviewView(DemoDb db, ReviewRecord r) => Review(
    id: r.id,
    bookingId: r.bookingId,
    staffId: r.staffId,
    customerName: _profileName(db, r.customerId).split(' ').first,
    rating: r.rating,
    comment: r.comment,
    createdAt: r.createdAt,
  );

  /// تقييم حقيقي فقط: صاحب الحجز، بعد اكتمال الزيارة، مرة واحدة لكل حجز.
  @override
  Future<Review> submitReview(String bookingId, int rating, {String? comment}) => _write((db) {
    final s = _require(db, {Role.customer});
    if (rating < 1 || rating > 5) throw DataException(ErrorCode.validation, 'اختر تقييماً من 1 إلى 5 نجوم.');
    final b = db.bookings.where((x) => x.id == bookingId).firstOrNull;
    if (b == null) throw DataException(ErrorCode.notFound);
    if (b.customerId != s.profile.id) throw DataException(ErrorCode.forbidden);
    if (b.status != BookingStatus.completed) {
      throw DataException(ErrorCode.invalidState, 'يمكن التقييم بعد اكتمال الزيارة فقط.');
    }
    if (db.reviews.any((r) => r.bookingId == bookingId)) {
      throw DataException(ErrorCode.invalidState, 'قيّمت هذه الزيارة مسبقاً.');
    }
    final c = comment?.trim();
    final r = ReviewRecord(
      id: db.nextId('rv'),
      bookingId: bookingId,
      customerId: s.profile.id,
      staffId: b.staffId,
      rating: rating,
      comment: (c == null || c.isEmpty) ? null : (c.length > 500 ? c.substring(0, 500) : c),
      createdAt: clock.now(),
    );
    db.reviews.add(r);
    return _reviewView(db, r);
  });

  @override
  Future<List<Review>> listStaffReviews(String staffId) => _read(
    (db) => (db.reviews.where((r) => r.staffId == staffId).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
        .take(50)
        .map((r) => _reviewView(db, r))
        .toList(),
  );

  // ───────────────────────── الإدارة ─────────────────────────

  @override
  Future<AdminStats> adminStats() => _read((db) {
    _admin(db);
    final now = clock.now();
    final today = time.today(now);
    final byStatus = {for (final s in BookingStatus.values) s: 0};
    final byStaff = <String, Map<BookingStatus, int>>{};
    for (final st in db.staff) {
      byStaff[_profileName(db, st.userId)] = {for (final s in BookingStatus.values) s: 0};
    }
    var todayConfirmed = 0;
    var upcoming = 0;
    for (final b in db.bookings) {
      byStatus[b.status] = byStatus[b.status]! + 1;
      final m = byStaff[_staffName(db, b.staffId)];
      if (m != null) m[b.status] = m[b.status]! + 1;
      if (b.status == BookingStatus.confirmed) {
        if (time.localDateOf(b.startsAt) == today) todayConfirmed++;
        if (b.startsAt.isAfter(now)) upcoming++;
      }
    }
    return AdminStats(
      byStatus: byStatus,
      byStaff: byStaff,
      todayConfirmed: todayConfirmed,
      upcomingConfirmed: upcoming,
      activeServices: db.services.where((s) => s.isActive).length,
      activeStaff: db.staff.where((s) => s.isActive).length,
    );
  });

  void _validateService(String name, int priceMinor) {
    if (name.trim().isEmpty) throw DataException(ErrorCode.validation, 'اسم الخدمة إلزامي.');
    if (priceMinor < 0) throw DataException(ErrorCode.validation, 'السعر لا يمكن أن يكون سالباً.');
  }

  @override
  Future<Service> adminCreateService({required String name, String description = '', required int priceMinor}) =>
      _write((db) {
        _admin(db);
        _validateService(name, priceMinor);
        final s = Service(
          id: db.nextId('sv'),
          name: name.trim(),
          description: description.trim(),
          priceMinor: priceMinor,
          isActive: true,
        );
        db.services.add(s);
        return s;
      });

  /// تعديل الاسم والوصف والسعر — لا يمس أسعار الحجوزات التاريخية (BR-14).
  @override
  Future<Service> adminUpdateService(
    String id, {
    required String name,
    String description = '',
    required int priceMinor,
  }) => _write((db) {
    _admin(db);
    _validateService(name, priceMinor);
    final i = db.services.indexWhere((s) => s.id == id);
    if (i < 0) throw DataException(ErrorCode.notFound);
    final s = db.services[i].copyWith(name: name.trim(), description: description.trim(), priceMinor: priceMinor);
    db.services[i] = s;
    return s;
  });

  @override
  Future<Service> adminSetServiceActive(String id, bool active) => _write((db) {
    _admin(db);
    final i = db.services.indexWhere((s) => s.id == id);
    if (i < 0) throw DataException(ErrorCode.notFound);
    if (!active) {
      final now = clock.now();
      final affected = db.bookings.where((b) => b.serviceId == id && _isFutureConfirmed(b, now));
      if (affected.isNotEmpty) _conflict(db, affected);
    }
    final s = db.services[i].copyWith(isActive: active);
    db.services[i] = s;
    return s;
  });

  /// إنشاء طبيب محلي مع ملف staff وحساب تجريبي متسقين (D-03).
  @override
  Future<StaffSummary> adminCreateStaff({
    required String fullName,
    String title = '',
    String specialty = 'general',
    List<String> serviceIds = const [],
    String? phone,
    String? password,
  }) => _write((db) {
    _admin(db);
    final name = fullName.trim();
    if (name.isEmpty) throw DataException(ErrorCode.validation, 'اسم الطبيب إلزامي.');
    for (final sid in serviceIds) {
      if (!db.services.any((s) => s.id == sid)) throw DataException(ErrorCode.notFound);
    }
    final profileId = db.nextId('u');
    db.profiles.add(Profile(id: profileId, fullName: name, role: Role.staff, createdAt: clock.now()));
    db.accounts.add(DemoAccount(id: db.nextId('acc'), displayName: name, profileId: profileId));
    final st = StaffProfile(
      id: db.nextId('st'),
      userId: profileId,
      isActive: true,
      title: title.trim(),
      specialty: specialty,
    );
    db.staff.add(st);
    for (final sid in serviceIds.toSet()) {
      db.staffServices.add(StaffService(staffId: st.id, serviceId: sid));
    }
    return _staffSummary(db, st);
  });

  @override
  Future<StaffSummary> adminUpdateStaff(
    String staffId, {
    required String fullName,
    required String title,
    String? specialty,
    ClinicLocation? clinic,
  }) => _write((db) {
    _admin(db);
    final name = fullName.trim();
    if (name.isEmpty) throw DataException(ErrorCode.validation, 'اسم الطبيب إلزامي.');
    final i = db.staff.indexWhere((s) => s.id == staffId);
    if (i < 0) throw DataException(ErrorCode.notFound);
    if (clinic != null && (clinic.lat.abs() > 90 || clinic.lng.abs() > 180)) {
      throw DataException(ErrorCode.validation, 'إحداثيات الموقع غير صالحة.');
    }
    final st = db.staff[i].copyWith(title: title.trim(), specialty: specialty, clinic: clinic);
    db.staff[i] = st;
    final pi = db.profiles.indexWhere((p) => p.id == st.userId);
    db.profiles[pi] = db.profiles[pi].copyWith(fullName: name);
    return _staffSummary(db, st);
  });

  @override
  Future<StaffSummary> adminSetStaffActive(String staffId, bool active) => _write((db) {
    _admin(db);
    final i = db.staff.indexWhere((s) => s.id == staffId);
    if (i < 0) throw DataException(ErrorCode.notFound);
    if (!active) {
      final now = clock.now();
      final affected = db.bookings.where((b) => b.staffId == staffId && _isFutureConfirmed(b, now));
      if (affected.isNotEmpty) _conflict(db, affected);
    }
    final st = db.staff[i].copyWith(isActive: active);
    db.staff[i] = st;
    return _staffSummary(db, st);
  });

  /// ربط/فك ربط طبيب بخدمة — الزوج فريد، وفك الربط يخضع لـ D-05 (AC-STAFF-01).
  @override
  Future<void> adminSetStaffService(String staffId, String serviceId, bool linked) => _write((db) {
    _admin(db);
    if (!db.staff.any((s) => s.id == staffId) || !db.services.any((s) => s.id == serviceId)) {
      throw DataException(ErrorCode.notFound);
    }
    final exists = db.staffServices.any((l) => l.staffId == staffId && l.serviceId == serviceId);
    if (linked) {
      if (!exists) db.staffServices.add(StaffService(staffId: staffId, serviceId: serviceId));
    } else if (exists) {
      final now = clock.now();
      final affected = db.bookings.where(
        (b) => b.staffId == staffId && b.serviceId == serviceId && _isFutureConfirmed(b, now),
      );
      if (affected.isNotEmpty) _conflict(db, affected);
      db.staffServices.removeWhere((l) => l.staffId == staffId && l.serviceId == serviceId);
    }
  });

  @override
  Future<StaffSchedule> adminStaffSchedule(String staffId) => _read((db) {
    _admin(db);
    final st = db.staff.where((s) => s.id == staffId).firstOrNull;
    if (st == null) throw DataException(ErrorCode.notFound);
    final hours = db.workingHours.where((h) => h.staffId == staffId).toList()
      ..sort(
        (a, b) => a.weekday != b.weekday ? a.weekday.compareTo(b.weekday) : a.startMinute.compareTo(b.startMinute),
      );
    final offs = db.timeOff.where((t) => t.staffId == staffId).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return StaffSchedule(staff: _staffSummary(db, st), hours: hours, timeOff: offs);
  });

  /// يتحقق أن حجوزات الطبيب المؤكدة القادمة ما زالت على الشبكة بعد تغيير الدوام.
  void _checkHoursChange(DemoDb db, String staffId) {
    final now = clock.now();
    final affected = db.bookings.where(
      (b) =>
          b.staffId == staffId && _isFutureConfirmed(b, now) && !engine.isOnGrid(db.workingHours, staffId, b.startsAt),
    );
    if (affected.isNotEmpty) _conflict(db, affected);
  }

  void _validatePeriod(DemoDb db, String staffId, int weekday, int start, int end, {String? excludeId}) {
    if (weekday < 1 || weekday > 7) throw DataException(ErrorCode.validation, 'يوم الأسبوع غير صالح.');
    if (start < 0 || end > 1440 || end <= start) {
      throw DataException(ErrorCode.validation, 'نهاية الدوام يجب أن تكون بعد بدايته في اليوم نفسه.');
    }
    if (end - start < SlotEngine.slotMinutes) {
      throw DataException(ErrorCode.validation, 'الفترة يجب أن تتسع لموعد واحد على الأقل (30 دقيقة).');
    }
    final clash = db.workingHours.any(
      (h) =>
          h.id != excludeId &&
          h.staffId == staffId &&
          h.weekday == weekday &&
          SlotEngine.periodsOverlap(start, end, h.startMinute, h.endMinute),
    );
    if (clash) throw DataException(ErrorCode.validation, 'الفترة تتداخل مع فترة دوام أخرى في اليوم نفسه.');
  }

  @override
  Future<WorkingHours> adminAddWorkingHours(String staffId, int weekday, int startMinute, int endMinute) =>
      _write((db) {
        _admin(db);
        if (!db.staff.any((s) => s.id == staffId)) throw DataException(ErrorCode.notFound);
        _validatePeriod(db, staffId, weekday, startMinute, endMinute);
        final h = WorkingHours(
          id: db.nextId('wh'),
          staffId: staffId,
          weekday: weekday,
          startMinute: startMinute,
          endMinute: endMinute,
        );
        db.workingHours.add(h);
        _checkHoursChange(db, staffId);
        return h;
      });

  @override
  Future<WorkingHours> adminUpdateWorkingHours(String id, int startMinute, int endMinute) => _write((db) {
    _admin(db);
    final i = db.workingHours.indexWhere((h) => h.id == id);
    if (i < 0) throw DataException(ErrorCode.notFound);
    final old = db.workingHours[i];
    _validatePeriod(db, old.staffId, old.weekday, startMinute, endMinute, excludeId: id);
    final h = WorkingHours(
      id: id,
      staffId: old.staffId,
      weekday: old.weekday,
      startMinute: startMinute,
      endMinute: endMinute,
    );
    db.workingHours[i] = h;
    _checkHoursChange(db, old.staffId);
    return h;
  });

  @override
  Future<void> adminDeleteWorkingHours(String id) => _write((db) {
    _admin(db);
    final h = db.workingHours.where((x) => x.id == id).firstOrNull;
    if (h == null) throw DataException(ErrorCode.notFound);
    db.workingHours.removeWhere((x) => x.id == id);
    _checkHoursChange(db, h.staffId);
  });

  /// إجازة (قد تمتد عدة أيام) — ترفض إن تعارضت مع حجز مؤكد قادم (D-05، D-14).
  @override
  Future<StaffTimeOff> adminAddTimeOff(String staffId, DateTime startsAt, DateTime endsAt, {String? reason}) => _write((
    db,
  ) {
    _admin(db);
    if (!db.staff.any((s) => s.id == staffId)) throw DataException(ErrorCode.notFound);
    final s = startsAt.toUtc();
    final e = endsAt.toUtc();
    if (!e.isAfter(s)) throw DataException(ErrorCode.validation, 'نهاية الإجازة يجب أن تكون بعد بدايتها.');
    final now = clock.now();
    final affected = db.bookings.where((b) => b.staffId == staffId && _isFutureConfirmed(b, now) && b.overlaps(s, e));
    if (affected.isNotEmpty) _conflict(db, affected);
    final t = StaffTimeOff(
      id: db.nextId('to'),
      staffId: staffId,
      startsAt: s,
      endsAt: e,
      reason: (reason?.trim().isEmpty ?? true) ? null : reason!.trim(),
    );
    db.timeOff.add(t);
    return t;
  });

  @override
  Future<void> adminDeleteTimeOff(String id) => _write((db) {
    _admin(db);
    if (!db.timeOff.any((t) => t.id == id)) throw DataException(ErrorCode.notFound);
    db.timeOff.removeWhere((t) => t.id == id);
  });
}
