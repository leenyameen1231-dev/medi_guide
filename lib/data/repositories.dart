import '../core/center_time.dart';
import '../core/errors.dart';
import 'models/models.dart';
import 'models/views.dart';
import 'source/data_source.dart';
import 'source/slot_engine.dart';

/// يحوّل أخطاء المصدر إلى AppFailure برسالة عربية.
Future<T> guard<T>(Future<T> Function() body) async {
  try {
    return await body();
  } on DataException catch (e) {
    throw AppFailure.from(e);
  }
}

class AuthRepository {
  AuthRepository(this._ds);
  final DataSource _ds;

  Future<List<DemoAccountView>> accounts() => guard(_ds.listDemoAccounts);
  Future<SessionInfo?> restore() => guard(_ds.currentSession);
  Future<SessionInfo> select(String accountId) => guard(() => _ds.selectDemoAccount(accountId));
  Future<SessionInfo> login(String phone, String password) => guard(() => _ds.login(phone, password));
  Future<SessionInfo> register(String name, String phone, String password) =>
      guard(() => _ds.register(name, phone, password));
  bool get usesRealAccounts => _ds.usesRealAccounts;
  Future<void> signOut() => guard(_ds.signOut);
  Future<Profile> updateName(String name) => guard(() => _ds.updateMyName(name));
  Future<void> resetDemo() => guard(_ds.resetDemoData);
}

class CatalogRepository {
  CatalogRepository(this._ds);
  final DataSource _ds;

  Future<List<Service>> services() => guard(_ds.listServices);
  Future<List<StaffSummary>> staff() => guard(_ds.listStaff);
  Future<List<StaffSummary>> eligibleStaff(String serviceId) => guard(() => _ds.listEligibleStaff(serviceId));
  Future<DoctorProfile> doctorProfile(String staffId) => guard(() => _ds.getDoctorProfile(staffId));
  Future<DoctorProfile> updateMyDoctorProfile(DoctorProfileInput input) =>
      guard(() => _ds.updateMyDoctorProfile(input));
}

class BookingResult {
  const BookingResult(this.booking, {this.recovered = false});
  final Booking booking;

  /// true إذا فُقد الرد ثم عُثر على الحجز عند التحقق (FR-25).
  final bool recovered;
}

class BookingRepository {
  BookingRepository(this._ds);
  final DataSource _ds;

  /// مفتاح طلب لم يُعرف مصيره — يُفحص قبل أي إعادة إرسال.
  String? _pendingKey;

  String _key(String serviceId, String staffId, DateTime startsAt) =>
      '$serviceId|$staffId|${startsAt.toUtc().toIso8601String()}';

  Future<List<Slot>> slots(String serviceId, String staffId, LocalDate date) =>
      guard(() => _ds.getAvailableSlots(serviceId: serviceId, staffId: staffId, date: date));

  Future<List<DaySlots>> staffAvailability(String staffId, {int days = 31}) =>
      guard(() => _ds.getStaffAvailability(staffId, days: days));

  LocalDate lastBookableDate(DateTime now) => SlotEngine(CenterTime.instance).lastBookableDate(now);

  /// ينشئ الحجز مع استعادة آمنة عند فقد الرد: يبحث عن الحجز قبل التكرار.
  Future<BookingResult> create({
    required String serviceId,
    required String staffId,
    required DateTime startsAt,
    String? dependentId,
  }) async {
    final key = _key(serviceId, staffId, startsAt);
    if (_pendingKey == key) {
      final found = await guard(() => _ds.findMyBooking(serviceId: serviceId, staffId: staffId, startsAt: startsAt));
      if (found != null) {
        _pendingKey = null;
        return BookingResult(found, recovered: true);
      }
    }
    try {
      final b = await _ds.createBooking(
        serviceId: serviceId,
        staffId: staffId,
        startsAt: startsAt,
        dependentId: dependentId,
      );
      _pendingKey = null;
      return BookingResult(b);
    } on DataException catch (e) {
      if (e.code != ErrorCode.responseUnknown) {
        _pendingKey = null;
        throw AppFailure.from(e);
      }
      _pendingKey = key;
      final found = await guard(() => _ds.findMyBooking(serviceId: serviceId, staffId: staffId, startsAt: startsAt));
      if (found != null) {
        _pendingKey = null;
        return BookingResult(found, recovered: true);
      }
      throw AppFailure.from(e);
    }
  }

  Future<List<BookingView>> myBookings() => guard(_ds.listMyBookings);
  Future<List<BookingView>> staffBookings() => guard(_ds.listStaffBookings);
  Future<List<BookingView>> allBookings([BookingFilter f = const BookingFilter()]) =>
      guard(() => _ds.listAllBookings(f));
  Future<Booking> cancel(String id, {String? reason}) => guard(() => _ds.cancelBooking(id, reason: reason));
  Future<Booking> complete(String id) => guard(() => _ds.completeBooking(id));
  Future<VisitNote?> visitNote(String bookingId) => guard(() => _ds.getVisitNote(bookingId));
  Future<VisitNote> saveVisitNote(String bookingId, VisitNote note) => guard(() => _ds.saveVisitNote(bookingId, note));
  Future<WaitlistEntry> joinWaitlist(String staffId, String serviceId, LocalDate date) =>
      guard(() => _ds.joinWaitlist(staffId, serviceId, date));
  Future<List<WaitlistEntry>> myWaitlist() => guard(_ds.listMyWaitlist);
  Future<void> leaveWaitlist(String id) => guard(() => _ds.leaveWaitlist(id));
  Future<List<AppNotification>> notifications() => guard(_ds.listNotifications);
  Future<void> markNotificationsRead() => guard(_ds.markNotificationsRead);
  Future<List<FamilyMember>> family() => guard(_ds.listFamily);
  Future<List<Conversation>> conversations() => guard(_ds.listConversations);
  Future<Conversation> openConversation(String staffId) => guard(() => _ds.openConversation(staffId));
  Future<List<ChatMessage>> messages(String id, {DateTime? after}) => guard(() => _ds.listMessages(id, after: after));
  Future<ChatMessage> sendMessage(String id, String body) => guard(() => _ds.sendMessage(id, body));
  Future<void> markConversationRead(String id) => guard(() => _ds.markConversationRead(id));
  Future<Conversation> setConversationOpen(String id, bool open) => guard(() => _ds.setConversationOpen(id, open));
  Future<FamilyMember> addFamilyMember(String name, String relation, int? birthYear) =>
      guard(() => _ds.addFamilyMember(name, relation, birthYear));
  Future<void> removeFamilyMember(String id) => guard(() => _ds.removeFamilyMember(id));
  Future<Review> review(String bookingId, int rating, String? comment) =>
      guard(() => _ds.submitReview(bookingId, rating, comment: comment));
  Future<List<Review>> staffReviews(String staffId) => guard(() => _ds.listStaffReviews(staffId));
}

class AdminRepository {
  AdminRepository(this._ds);
  final DataSource _ds;

  Future<AdminStats> stats() => guard(_ds.adminStats);

  Future<Service> createService(String name, String description, int priceMinor) =>
      guard(() => _ds.adminCreateService(name: name, description: description, priceMinor: priceMinor));
  Future<Service> updateService(String id, String name, String description, int priceMinor) =>
      guard(() => _ds.adminUpdateService(id, name: name, description: description, priceMinor: priceMinor));
  Future<Service> setServiceActive(String id, bool active) => guard(() => _ds.adminSetServiceActive(id, active));

  Future<StaffSummary> createStaff(
    String name,
    String title,
    List<String> serviceIds, {
    String specialty = 'general',
    String? phone,
    String? password,
  }) => guard(
    () => _ds.adminCreateStaff(
      fullName: name,
      title: title,
      specialty: specialty,
      serviceIds: serviceIds,
      phone: phone,
      password: password,
    ),
  );
  Future<StaffSummary> updateStaff(String id, String name, String title, {String? specialty, ClinicLocation? clinic}) =>
      guard(() => _ds.adminUpdateStaff(id, fullName: name, title: title, specialty: specialty, clinic: clinic));
  Future<StaffSummary> setStaffActive(String id, bool active) => guard(() => _ds.adminSetStaffActive(id, active));
  Future<void> setStaffService(String staffId, String serviceId, bool linked) =>
      guard(() => _ds.adminSetStaffService(staffId, serviceId, linked));

  Future<StaffSchedule> schedule(String staffId) => guard(() => _ds.adminStaffSchedule(staffId));
  Future<DoctorProfile> updateDoctorProfile(String staffId, DoctorProfileInput input) =>
      guard(() => _ds.adminUpdateDoctorProfile(staffId, input));
  Future<WorkingHours> addHours(String staffId, int weekday, int start, int end) =>
      guard(() => _ds.adminAddWorkingHours(staffId, weekday, start, end));
  Future<WorkingHours> updateHours(String id, int start, int end) =>
      guard(() => _ds.adminUpdateWorkingHours(id, start, end));
  Future<void> deleteHours(String id) => guard(() => _ds.adminDeleteWorkingHours(id));
  Future<StaffTimeOff> addTimeOff(String staffId, DateTime s, DateTime e, String? reason) =>
      guard(() => _ds.adminAddTimeOff(staffId, s, e, reason: reason));
  Future<void> deleteTimeOff(String id) => guard(() => _ds.adminDeleteTimeOff(id));
}
