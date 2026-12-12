// اختبار تكامل حقيقي مع السيرفر. يعمل فقط عند ضبط MAWIDI_SERVER، مثلاً:
//   (cd ai-server && PORT=8799 DB_PATH=:memory: npm start)
//   MAWIDI_SERVER=http://localhost:8799 flutter test test/remote_integration_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mawidi/core/center_time.dart';
import 'package:mawidi/core/errors.dart';
import 'package:mawidi/data/models/models.dart';
import 'package:mawidi/data/remote/remote_data_source.dart';
import 'package:mawidi/data/remote/server_config.dart';
import 'package:mawidi/data/repositories.dart';

void main() {
  final url = Platform.environment['MAWIDI_SERVER'];
  final skip = url == null ? 'MAWIDI_SERVER غير مضبوط' : null;

  RemoteDataSource device() => RemoteDataSource(ServerConfig.memory(url: url, mode: BackendMode.server));

  test('حجز من «اللابتوب» يظهر على «الموبايل» وعند الطبيب والمدير', () async {
    final laptop = device();
    final phone = device();
    await laptop.login('0944111222', '123456');
    await phone.login('0944 111 222', '123456');

    // أقرب موعد متاح عند د. أحمد
    final days = await laptop.getStaffAvailability('st-a');
    final slot = days.expand((d) => d.slots).firstWhere((s) => s.startsAt.isAfter(DateTime.now().toUtc().add(const Duration(hours: 3))));
    final b = await laptop.createBooking(serviceId: 'sv-general', staffId: 'st-a', startsAt: slot.startsAt);
    expect(b.status, BookingStatus.confirmed);

    final onPhone = await phone.listMyBookings();
    expect(onPhone.map((v) => v.booking.id), contains(b.id));

    final doctor = device();
    await doctor.login('0911000001', 'doctor123');
    final mine = await doctor.listStaffBookings();
    final v = mine.firstWhere((x) => x.booking.id == b.id);
    expect(v.customerName, 'سارة الخطيب');
    expect(v.customerPhone, isNull);

    // مراجع آخر على جهاز ثالث لا يستطيع حجز نفس الموعد
    final other = device();
    await other.login('0933555777', '123456');
    await expectLater(
      () => other.createBooking(serviceId: 'sv-general', staffId: 'st-a', startsAt: slot.startsAt),
      throwsA(isA<DataException>().having((e) => e.code, 'code', ErrorCode.slotTaken)),
    );
    final after = await other.getAvailableSlots(
      serviceId: 'sv-general',
      staffId: 'st-a',
      date: CenterTime.instance.localDateOf(slot.startsAt),
    );
    expect(after.any((s) => s.startsAt.isAtSameMomentAs(slot.startsAt)), isFalse);

    // الجلسة تبقى بعد «إعادة فتح التطبيق» (نفس الرمز)
    final reopened = RemoteDataSource(
      ServerConfig.memory(url: url, mode: BackendMode.server)..setToken(laptop.config.token),
    );
    expect((await reopened.currentSession())!.profile.fullName, 'سارة الخطيب');

    // الإلغاء من الموبايل يظهر على اللابتوب
    final cancelled = await phone.cancelBooking(b.id);
    expect(cancelled.status, BookingStatus.cancelled);
    expect((await laptop.listMyBookings()).firstWhere((x) => x.id == b.id).status, BookingStatus.cancelled);
  }, skip: skip);

  test('تسجيل حساب جديد، وكلمة سر خاطئة، والخروج', () async {
    final d = device();
    final phone = '0955${DateTime.now().millisecondsSinceEpoch % 1000000}'.padRight(10, '0').substring(0, 10);
    final s = await d.register('مراجع اختبار', phone, 'secret1');
    expect(s.role, Role.customer);
    await d.signOut();
    expect(await d.currentSession(), isNull);
    final repo = AuthRepository(device());
    await expectLater(
      repo.login(phone, 'wrong'),
      throwsA(isA<AppFailure>().having((e) => e.message, 'm', contains('غير صحيحة'))),
    );
  }, skip: skip);

  test('المراجع لا يصل لعمليات الإدارة', () async {
    final d = device();
    await d.login('0944111222', '123456');
    await expectLater(d.adminStats, throwsA(isA<DataException>().having((e) => e.code, 'code', ErrorCode.forbidden)));
  }, skip: skip);

  test('الميزات الجديدة عبر الشبكة: ملف الطبيب، العائلة، قائمة الانتظار، الإشعارات', () async {
    final sara = device();
    await sara.login('0944111222', '123456');

    final profile = await sara.getDoctorProfile('st-a');
    expect(profile.bio, isNotNull);
    expect(profile.hours, isNotEmpty);

    final kid = await sara.addFamilyMember('طفل اختبار', 'ابن', 2020);
    expect((await sara.listFamily()).any((f) => f.id == kid.id), isTrue);

    final days = await sara.getStaffAvailability('st-a');
    final slot = days.expand((d) => d.slots).firstWhere((s) => s.startsAt.isAfter(DateTime.now().toUtc().add(const Duration(hours: 3))));
    final b = await sara.createBooking(serviceId: 'sv-general', staffId: 'st-a', startsAt: slot.startsAt, dependentId: kid.id);
    final mine = await sara.listMyBookings();
    expect(mine.firstWhere((v) => v.id == b.id).patientName, 'طفل اختبار');

    final moh = device();
    await moh.login('0933555777', '123456');
    final day = CenterTime.instance.localDateOf(slot.startsAt);
    await moh.joinWaitlist('st-a', 'sv-general', day);
    await sara.cancelBooking(b.id);
    final notes = await moh.listNotifications();
    expect(notes.any((n) => n.kind == 'waitlist'), isTrue);
    await moh.markNotificationsRead();
    await sara.removeFamilyMember(kid.id);
  }, skip: skip);

  test('المحادثة الآمنة عبر الشبكة: مريض ↔ طبيب، والمدير ممنوع', () async {
    final sara = device();
    await sara.login('0944111222', '123456');
    final days = await sara.getStaffAvailability('st-a');
    final slot = days.expand((d) => d.slots).firstWhere((s) => s.startsAt.isAfter(DateTime.now().toUtc().add(const Duration(hours: 3))));
    final b = await sara.createBooking(serviceId: 'sv-general', staffId: 'st-a', startsAt: slot.startsAt);

    final c = await sara.openConversation('st-a');
    final m = await sara.sendMessage(c.id, 'مرحباً دكتور، عندي سؤال');
    expect(m.fromMe, isTrue);

    final doctor = device();
    await doctor.login('0911000001', 'doctor123');
    final list = await doctor.listConversations();
    final dc = list.firstWhere((x) => x.id == c.id);
    expect(dc.unread, greaterThan(0));
    final msgs = await doctor.listMessages(c.id);
    expect(msgs.last.body, 'مرحباً دكتور، عندي سؤال');
    expect(msgs.last.fromMe, isFalse);
    await doctor.markConversationRead(c.id);
    await doctor.sendMessage(c.id, 'أهلاً، تفضلي');
    final newer = await sara.listMessages(c.id, after: m.createdAt);
    expect(newer.map((x) => x.body), contains('أهلاً، تفضلي'));

    final admin = device();
    await admin.login('0911000000', 'admin123');
    await expectLater(() => admin.listMessages(c.id), throwsA(isA<DataException>()));

    final closed = await doctor.setConversationOpen(c.id, false);
    expect(closed.isOpen, isFalse);
    await expectLater(() => sara.sendMessage(c.id, 'رسالة'), throwsA(isA<DataException>()));
    await doctor.setConversationOpen(c.id, true);
    await sara.cancelBooking(b.id);
  }, skip: skip);
}
