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
    final slot = days.expand((d) => d.slots).first;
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
}
