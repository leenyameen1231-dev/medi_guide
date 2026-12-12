import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/center_time.dart';
import '../../core/errors.dart';
import '../models/models.dart';
import '../models/views.dart';
import '../source/data_source.dart';
import 'server_config.dart';

/// مصدر البيانات المشترك: كل الأجهزة تقرأ وتكتب على نفس السيرفر،
/// والسيرفر يطبق كل القواعد والصلاحيات (الجهاز لا يُوثق به).
class RemoteDataSource implements DataSource {
  RemoteDataSource(this.config, {http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final ServerConfig config;
  final http.Client _http;

  /// السيرفر المجاني ينام بعد فترة خمول ويحتاج حتى دقيقة ليستيقظ.
  static const _timeout = Duration(seconds: 75);

  @override
  bool get usesRealAccounts => true;

  // ─────────────── HTTP ───────────────

  Future<Object?> _call(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String>? query,
    bool unknownOnNetworkError = false,
  }) async {
    final uri = Uri.parse('${config.url}$path').replace(queryParameters: query);
    final headers = {
      'Content-Type': 'application/json',
      if (config.token != null) 'Authorization': 'Bearer ${config.token}',
    };
    http.Response res;
    try {
      final req = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) req.body = jsonEncode(body);
      res = await http.Response.fromStream(await _http.send(req).timeout(_timeout)).timeout(_timeout);
    } catch (e) {
      // إذا ضاع رد عملية كتابة لا نفترض فشلها (FR-25): الـ Repository يتحقق قبل التكرار.
      if (unknownOnNetworkError) throw DataException(ErrorCode.responseUnknown);
      throw DataException(ErrorCode.network, networkErrorText(e, uri.host));
    }
    Object? json;
    try {
      json = res.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw DataException(ErrorCode.network, 'رد غير مفهوم من السيرفر.');
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return json;

    final err = json is Map ? json.cast<String, Object?>() : const <String, Object?>{};
    final codeName = err['error'] as String?;
    if (codeName == 'rate_limited') {
      throw DataException(ErrorCode.validation, 'محاولات كثيرة خلال وقت قصير. انتظر دقيقة ثم حاول.');
    }
    final code = ErrorCode.values.asNameMap()[codeName] ?? ErrorCode.network;
    if (code == ErrorCode.authRequired && config.token != null && !path.startsWith('/api/auth/')) {
      await config.setToken(null); // جلسة منتهية
    }
    final affected = (err['affected'] as List? ?? const [])
        .map((e) => bookingViewFromJson((e as Map).cast<String, Object?>()))
        .toList();
    throw DataException(code, err['detail'] as String?, affected);
  }

  Map<String, Object?> _map(Object? o) => (o as Map).cast<String, Object?>();
  List<Map<String, Object?>> _list(Object? o) => (o as List).map(_map).toList();

  Future<SessionInfo> _startSession(Object? res) async {
    final m = _map(res);
    await config.setToken(m['token'] as String);
    return sessionFromJson(_map(m['session']));
  }

  // ─────────────── الحساب ───────────────

  @override
  Future<SessionInfo> login(String phone, String password) async =>
      _startSession(await _call('POST', '/api/auth/login', body: {'phone': phone, 'password': password}));

  @override
  Future<SessionInfo> register(String fullName, String phone, String password) async => _startSession(
    await _call('POST', '/api/auth/register', body: {'fullName': fullName, 'phone': phone, 'password': password}),
  );

  @override
  Future<SessionInfo?> currentSession() async {
    if (config.token == null) return null;
    try {
      return sessionFromJson(_map(await _call('GET', '/api/me')));
    } on DataException catch (e) {
      if (e.code == ErrorCode.authRequired) return null;
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _call('POST', '/api/auth/logout');
    } catch (_) {
      // حتى دون اتصال: نحذف الرمز محلياً.
    }
    await config.setToken(null);
  }

  @override
  Future<Profile> updateMyName(String fullName) async =>
      Profile.fromJson(_map(await _call('PUT', '/api/me', body: {'fullName': fullName})));

  @override
  Future<List<DemoAccountView>> listDemoAccounts() async => const [];

  @override
  Future<SessionInfo> selectDemoAccount(String accountId) async =>
      throw DataException(ErrorCode.forbidden, 'سجّل الدخول برقم الموبايل وكلمة السر.');

  @override
  Future<void> resetDemoData() async =>
      throw DataException(ErrorCode.forbidden, 'إعادة الضبط غير متاحة على السيرفر المشترك.');

  // ─────────────── الكتالوج ───────────────

  @override
  Future<List<Service>> listServices() async =>
      _list(await _call('GET', '/api/services')).map(Service.fromJson).toList();

  @override
  Future<List<StaffSummary>> listStaff() async => _list(await _call('GET', '/api/staff')).map(staffFromJson).toList();

  @override
  Future<List<StaffSummary>> listEligibleStaff(String serviceId) async =>
      _list(await _call('GET', '/api/services/${Uri.encodeComponent(serviceId)}/staff')).map(staffFromJson).toList();

  @override
  Future<List<DaySlots>> getStaffAvailability(String staffId, {int days = 31}) async => _list(
    await _call('GET', '/api/staff/${Uri.encodeComponent(staffId)}/availability', query: {'days': '$days'}),
  ).map(daySlotsFromJson).toList();

  @override
  Future<List<Slot>> getAvailableSlots({
    required String serviceId,
    required String staffId,
    required LocalDate date,
  }) async => _list(
    await _call('GET', '/api/slots', query: {'serviceId': serviceId, 'staffId': staffId, 'date': '$date'}),
  ).map(slotFromJson).toList();

  // ─────────────── الحجوزات ───────────────

  @override
  Future<Booking> createBooking({
    required String serviceId,
    required String staffId,
    required DateTime startsAt,
    String? dependentId,
  }) async => Booking.fromJson(
    _map(
      await _call(
        'POST',
        '/api/bookings',
        body: {
          'serviceId': serviceId,
          'staffId': staffId,
          'startsAt': startsAt.toUtc().toIso8601String(),
          'dependentId': dependentId,
        },
        unknownOnNetworkError: true,
      ),
    ),
  );

  @override
  Future<Booking?> findMyBooking({
    required String serviceId,
    required String staffId,
    required DateTime startsAt,
  }) async {
    final r = await _call(
      'GET',
      '/api/bookings/find',
      query: {'serviceId': serviceId, 'staffId': staffId, 'startsAt': startsAt.toUtc().toIso8601String()},
    );
    return r == null ? null : Booking.fromJson(_map(r));
  }

  @override
  Future<List<BookingView>> listMyBookings() async =>
      _list(await _call('GET', '/api/bookings/mine')).map(bookingViewFromJson).toList();

  @override
  Future<List<BookingView>> listStaffBookings() async =>
      _list(await _call('GET', '/api/bookings/staff')).map(bookingViewFromJson).toList();

  @override
  Future<List<BookingView>> listAllBookings([BookingFilter filter = const BookingFilter()]) async => _list(
    await _call(
      'GET',
      '/api/bookings',
      query: {
        if (filter.staffId != null) 'staffId': filter.staffId!,
        if (filter.status != null) 'status': filter.status!.name,
        if (filter.date != null) 'date': '${CenterTime.instance.localDateOf(filter.date!)}',
      },
    ),
  ).map(bookingViewFromJson).toList();

  @override
  Future<Booking> cancelBooking(String bookingId, {String? reason}) async => Booking.fromJson(
    _map(await _call('POST', '/api/bookings/${Uri.encodeComponent(bookingId)}/cancel', body: {'reason': reason})),
  );

  @override
  Future<Booking> completeBooking(String bookingId) async => Booking.fromJson(
    _map(await _call('POST', '/api/bookings/${Uri.encodeComponent(bookingId)}/complete', body: const {})),
  );

  // ─────────────── الإشعارات وقائمة الانتظار ───────────────

  @override
  Future<List<AppNotification>> listNotifications() async =>
      _list(await _call('GET', '/api/notifications')).map(notificationFromJson).toList();

  @override
  Future<void> markNotificationsRead() async => _call('POST', '/api/notifications/read', body: const {});

  @override
  Future<WaitlistEntry> joinWaitlist(String staffId, String serviceId, LocalDate date) async => waitlistFromJson(
    _map(await _call('POST', '/api/waitlist', body: {'staffId': staffId, 'serviceId': serviceId, 'date': '$date'})),
  );

  @override
  Future<List<WaitlistEntry>> listMyWaitlist() async =>
      _list(await _call('GET', '/api/waitlist')).map(waitlistFromJson).toList();

  @override
  Future<void> leaveWaitlist(String id) async => _call('DELETE', '/api/waitlist/${Uri.encodeComponent(id)}');

  // ─────────────── السجل الطبي ───────────────

  @override
  Future<VisitNote?> getVisitNote(String bookingId) async {
    final r = await _call('GET', '/api/bookings/${Uri.encodeComponent(bookingId)}/note');
    return r == null ? null : visitNoteFromJson(_map(r));
  }

  @override
  Future<VisitNote> saveVisitNote(String bookingId, VisitNote note) async => visitNoteFromJson(
    _map(await _call('PUT', '/api/bookings/${Uri.encodeComponent(bookingId)}/note', body: note.toJson())),
  );

  // ─────────────── ملف الطبيب ───────────────

  @override
  Future<DoctorProfile> getDoctorProfile(String staffId) async =>
      doctorProfileFromJson(_map(await _call('GET', '/api/staff/${Uri.encodeComponent(staffId)}/profile')));

  @override
  Future<DoctorProfile> adminUpdateDoctorProfile(String staffId, DoctorProfileInput input) async =>
      doctorProfileFromJson(
        _map(await _call('PUT', '/api/admin/staff/${Uri.encodeComponent(staffId)}/profile', body: input.toJson())),
      );

  @override
  Future<DoctorProfile> updateMyDoctorProfile(DoctorProfileInput input) async =>
      doctorProfileFromJson(_map(await _call('PUT', '/api/me/doctor-profile', body: input.toJson())));

  // ─────────────── أفراد العائلة ───────────────

  @override
  Future<List<FamilyMember>> listFamily() async =>
      _list(await _call('GET', '/api/family')).map(familyFromJson).toList();

  @override
  Future<FamilyMember> addFamilyMember(String fullName, String relation, int? birthYear) async => familyFromJson(
    _map(
      await _call('POST', '/api/family', body: {'fullName': fullName, 'relation': relation, 'birthYear': birthYear}),
    ),
  );

  @override
  Future<void> removeFamilyMember(String id) async => _call('DELETE', '/api/family/${Uri.encodeComponent(id)}');

  // ─────────────── المحادثة الآمنة ───────────────

  @override
  Future<List<Conversation>> listConversations() async =>
      _list(await _call('GET', '/api/conversations')).map(conversationFromJson).toList();

  @override
  Future<Conversation> openConversation(String staffId) async =>
      conversationFromJson(_map(await _call('POST', '/api/conversations', body: {'staffId': staffId})));

  @override
  Future<List<ChatMessage>> listMessages(String conversationId, {DateTime? after}) async => _list(
    await _call(
      'GET',
      '/api/conversations/${Uri.encodeComponent(conversationId)}/messages',
      query: after == null ? null : {'after': after.toUtc().toIso8601String()},
    ),
  ).map(chatMessageFromJson).toList();

  @override
  Future<ChatMessage> sendMessage(String conversationId, String body) async => chatMessageFromJson(
    _map(await _call('POST', '/api/conversations/${Uri.encodeComponent(conversationId)}/messages', body: {'body': body})),
  );

  @override
  Future<void> markConversationRead(String conversationId) async =>
      _call('POST', '/api/conversations/${Uri.encodeComponent(conversationId)}/read', body: const {});

  @override
  Future<Conversation> setConversationOpen(String conversationId, bool open) async => conversationFromJson(
    _map(await _call('POST', '/api/conversations/${Uri.encodeComponent(conversationId)}/open', body: {'open': open})),
  );

  // ─────────────── التقييمات ───────────────

  @override
  Future<Review> submitReview(String bookingId, int rating, {String? comment}) async => reviewFromJson(
    _map(
      await _call(
        'POST',
        '/api/bookings/${Uri.encodeComponent(bookingId)}/review',
        body: {'rating': rating, 'comment': comment},
      ),
    ),
  );

  @override
  Future<List<Review>> listStaffReviews(String staffId) async =>
      _list(await _call('GET', '/api/staff/${Uri.encodeComponent(staffId)}/reviews')).map(reviewFromJson).toList();

  // ─────────────── الإدارة ───────────────

  @override
  Future<AdminStats> adminStats() async => adminStatsFromJson(_map(await _call('GET', '/api/admin/stats')));

  @override
  Future<Service> adminCreateService({required String name, String description = '', required int priceMinor}) async =>
      Service.fromJson(
        _map(
          await _call(
            'POST',
            '/api/admin/services',
            body: {'name': name, 'description': description, 'priceMinor': priceMinor},
          ),
        ),
      );

  @override
  Future<Service> adminUpdateService(
    String id, {
    required String name,
    String description = '',
    required int priceMinor,
  }) async => Service.fromJson(
    _map(
      await _call(
        'PUT',
        '/api/admin/services/${Uri.encodeComponent(id)}',
        body: {'name': name, 'description': description, 'priceMinor': priceMinor},
      ),
    ),
  );

  @override
  Future<Service> adminSetServiceActive(String id, bool active) async => Service.fromJson(
    _map(await _call('POST', '/api/admin/services/${Uri.encodeComponent(id)}/active', body: {'active': active})),
  );

  @override
  Future<StaffSummary> adminCreateStaff({
    required String fullName,
    String title = '',
    String specialty = 'general',
    List<String> serviceIds = const [],
    String? phone,
    String? password,
  }) async => staffFromJson(
    _map(
      await _call(
        'POST',
        '/api/admin/staff',
        body: {
          'fullName': fullName,
          'title': title,
          'specialty': specialty,
          'serviceIds': serviceIds,
          'phone': phone,
          'password': password,
        },
      ),
    ),
  );

  @override
  Future<StaffSummary> adminUpdateStaff(
    String staffId, {
    required String fullName,
    required String title,
    String? specialty,
    ClinicLocation? clinic,
  }) async => staffFromJson(
    _map(
      await _call(
        'PUT',
        '/api/admin/staff/${Uri.encodeComponent(staffId)}',
        body: {'fullName': fullName, 'title': title, 'specialty': specialty, 'clinic': clinic?.toJson()},
      ),
    ),
  );

  @override
  Future<StaffSummary> adminSetStaffActive(String staffId, bool active) async => staffFromJson(
    _map(await _call('POST', '/api/admin/staff/${Uri.encodeComponent(staffId)}/active', body: {'active': active})),
  );

  @override
  Future<void> adminSetStaffService(String staffId, String serviceId, bool linked) async => _call(
    'POST',
    '/api/admin/staff/${Uri.encodeComponent(staffId)}/services',
    body: {'serviceId': serviceId, 'linked': linked},
  );

  @override
  Future<StaffSchedule> adminStaffSchedule(String staffId) async =>
      staffScheduleFromJson(_map(await _call('GET', '/api/admin/staff/${Uri.encodeComponent(staffId)}/schedule')));

  @override
  Future<WorkingHours> adminAddWorkingHours(String staffId, int weekday, int startMinute, int endMinute) async =>
      WorkingHours.fromJson(
        _map(
          await _call(
            'POST',
            '/api/admin/staff/${Uri.encodeComponent(staffId)}/hours',
            body: {'weekday': weekday, 'start': startMinute, 'end': endMinute},
          ),
        ),
      );

  @override
  Future<WorkingHours> adminUpdateWorkingHours(String id, int startMinute, int endMinute) async =>
      WorkingHours.fromJson(
        _map(
          await _call(
            'PUT',
            '/api/admin/hours/${Uri.encodeComponent(id)}',
            body: {'start': startMinute, 'end': endMinute},
          ),
        ),
      );

  @override
  Future<void> adminDeleteWorkingHours(String id) async =>
      _call('DELETE', '/api/admin/hours/${Uri.encodeComponent(id)}');

  @override
  Future<StaffTimeOff> adminAddTimeOff(String staffId, DateTime startsAt, DateTime endsAt, {String? reason}) async =>
      StaffTimeOff.fromJson(
        _map(
          await _call(
            'POST',
            '/api/admin/staff/${Uri.encodeComponent(staffId)}/timeoff',
            body: {
              'startsAt': startsAt.toUtc().toIso8601String(),
              'endsAt': endsAt.toUtc().toIso8601String(),
              'reason': reason,
            },
          ),
        ),
      );

  @override
  Future<void> adminDeleteTimeOff(String id) async => _call('DELETE', '/api/admin/timeoff/${Uri.encodeComponent(id)}');
}

/// رسالة تشرح سبب فشل الاتصال، مع الرمز التقني لتسهيل حل المشكلة.
String networkErrorText(Object e, String host) {
  final s = e.toString();
  final lower = s.toLowerCase();
  final String hint;
  if (e is TimeoutException || lower.contains('timeout')) {
    hint = 'السيرفر تأخر بالرد. إن كان نائماً فقد يحتاج دقيقة، أعد المحاولة.';
  } else if (lower.contains('host lookup') || lower.contains('no address') || lower.contains('nodename')) {
    hint =
        'لم يتمكن الجهاز من إيجاد عنوان السيرفر ($host). غالباً شبكتك تحجبه: '
        'فعّل «DNS خاص» من إعدادات الموبايل (dns.google) أو استخدم VPN ثم أعد المحاولة.';
  } else if (lower.contains('handshake') || lower.contains('certificate')) {
    hint = 'فشل الاتصال الآمن مع السيرفر (شهادة). تأكد من تاريخ ووقت الموبايل أو جرّب شبكة أخرى.';
  } else if (lower.contains('connection refused') ||
      lower.contains('connection reset') ||
      lower.contains('network is unreachable')) {
    hint = 'تم رفض الاتصال أو قطعه. تأكد من الإنترنت وجرّب شبكة أخرى.';
  } else {
    hint = 'تعذر الاتصال بالسيرفر. تأكد من الإنترنت وحاول مجدداً.';
  }
  final tech = s.length > 120 ? '${s.substring(0, 120)}…' : s;
  return '$hint\n($tech)';
}
