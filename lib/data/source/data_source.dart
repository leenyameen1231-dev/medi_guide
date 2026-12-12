import '../../core/center_time.dart';
import '../models/models.dart';
import '../models/views.dart';

/// عقد مصدر البيانات. له تنفيذان:
/// - RemoteDataSource: السيرفر المشترك (الحجز يظهر على كل الأجهزة) — الافتراضي.
/// - LocalFakeDataSource: نسخة محلية على الجهاز (للتجربة دون إنترنت وللاختبارات).
abstract class DataSource {
  /// true: تسجيل دخول برقم الموبايل وكلمة السر. false: اختيار حساب تجريبي.
  bool get usesRealAccounts;

  // الحساب
  Future<List<DemoAccountView>> listDemoAccounts();
  Future<SessionInfo> selectDemoAccount(String accountId);
  Future<SessionInfo> login(String phone, String password);
  Future<SessionInfo> register(String fullName, String phone, String password);
  Future<SessionInfo?> currentSession();
  Future<void> signOut();
  Future<Profile> updateMyName(String fullName);
  Future<void> resetDemoData();

  // الكتالوج والمواعيد
  Future<List<Service>> listServices();
  Future<List<StaffSummary>> listEligibleStaff(String serviceId);
  Future<List<StaffSummary>> listStaff();
  Future<List<DaySlots>> getStaffAvailability(String staffId, {int days = 31});
  Future<List<Slot>> getAvailableSlots({required String serviceId, required String staffId, required LocalDate date});

  // الحجوزات
  Future<Booking> createBooking({
    required String serviceId,
    required String staffId,
    required DateTime startsAt,
    String? dependentId,
  });
  Future<Booking?> findMyBooking({required String serviceId, required String staffId, required DateTime startsAt});
  Future<List<BookingView>> listMyBookings();
  Future<List<BookingView>> listStaffBookings();
  Future<List<BookingView>> listAllBookings([BookingFilter filter = const BookingFilter()]);
  Future<Booking> cancelBooking(String bookingId, {String? reason});
  Future<Booking> completeBooking(String bookingId);

  // الإشعارات وقائمة الانتظار
  Future<List<AppNotification>> listNotifications();
  Future<void> markNotificationsRead();
  Future<WaitlistEntry> joinWaitlist(String staffId, String serviceId, LocalDate date);
  Future<List<WaitlistEntry>> listMyWaitlist();
  Future<void> leaveWaitlist(String id);

  // السجل الطبي
  Future<VisitNote?> getVisitNote(String bookingId);
  Future<VisitNote> saveVisitNote(String bookingId, VisitNote note);

  // ملف الطبيب
  Future<DoctorProfile> getDoctorProfile(String staffId);
  Future<DoctorProfile> adminUpdateDoctorProfile(String staffId, DoctorProfileInput input);
  Future<DoctorProfile> updateMyDoctorProfile(DoctorProfileInput input);

  // أفراد العائلة
  Future<List<FamilyMember>> listFamily();
  Future<FamilyMember> addFamilyMember(String fullName, String relation, int? birthYear);
  Future<void> removeFamilyMember(String id);

  // المحادثة الآمنة
  Future<List<Conversation>> listConversations();
  Future<Conversation> openConversation(String staffId);
  Future<List<ChatMessage>> listMessages(String conversationId, {DateTime? after});
  Future<ChatMessage> sendMessage(String conversationId, String body);
  Future<void> markConversationRead(String conversationId);
  Future<Conversation> setConversationOpen(String conversationId, bool open);

  // التقييمات
  Future<Review> submitReview(String bookingId, int rating, {String? comment});
  Future<List<Review>> listStaffReviews(String staffId);

  // الإدارة
  Future<AdminStats> adminStats();
  Future<Service> adminCreateService({required String name, String description = '', required int priceMinor});
  Future<Service> adminUpdateService(
    String id, {
    required String name,
    String description = '',
    required int priceMinor,
  });
  Future<Service> adminSetServiceActive(String id, bool active);
  Future<StaffSummary> adminCreateStaff({
    required String fullName,
    String title = '',
    String specialty = 'general',
    List<String> serviceIds = const [],
    String? phone,
    String? password,
  });
  Future<StaffSummary> adminUpdateStaff(
    String staffId, {
    required String fullName,
    required String title,
    String? specialty,
    ClinicLocation? clinic,
  });
  Future<StaffSummary> adminSetStaffActive(String staffId, bool active);
  Future<void> adminSetStaffService(String staffId, String serviceId, bool linked);
  Future<StaffSchedule> adminStaffSchedule(String staffId);
  Future<WorkingHours> adminAddWorkingHours(String staffId, int weekday, int startMinute, int endMinute);
  Future<WorkingHours> adminUpdateWorkingHours(String id, int startMinute, int endMinute);
  Future<void> adminDeleteWorkingHours(String id);
  Future<StaffTimeOff> adminAddTimeOff(String staffId, DateTime startsAt, DateTime endsAt, {String? reason});
  Future<void> adminDeleteTimeOff(String id);
}
