import 'package:flutter_test/flutter_test.dart';
import 'package:mawidi/core/center_time.dart';
import 'package:mawidi/core/clock.dart';
import 'package:mawidi/core/errors.dart';
import 'package:mawidi/data/models/models.dart';
import 'package:mawidi/data/source/local_fake_data_source.dart';
import 'package:mawidi/data/storage/storage.dart';

final ct = CenterTime.instance;

/// الآن الافتراضي: الثلاثاء 2026-12-01 08:00 بتوقيت دمشق.
final baseNow = ct.localToUtc(const LocalDate(2026, 12, 1), 8 * 60)!;

/// يوم الاختبار: الخميس 2026-12-03.
const dayD = LocalDate(2026, 12, 3);

DateTime at(LocalDate d, String hhmm) => ct.localToUtc(d, parseMinute(hhmm)!)!;

/// Fixtures وفق 05: زبونان، أربعة موظفين، مدير، SV-A مرتبطة بأحمد، SV-B غير مرتبطة به، SV-OFF معطلة.
/// دوام أحمد 09:00–13:00 كل الأيام، وغياب 11:00–12:00 يوم D.
DemoDb fixture(DateTime now, CenterTime time) {
  final created = now.subtract(const Duration(days: 1));
  Profile p(String id, String name, Role r) =>
      Profile(id: id, fullName: name, role: r, createdAt: created, phone: r == Role.customer ? '09$id' : null);
  final profiles = [
    p('C-A', 'زبون أ', Role.customer),
    p('C-B', 'زبون ب', Role.customer),
    p('U-SA', 'أحمد', Role.staff),
    p('U-SB', 'بشير', Role.staff),
    p('U-SC', 'جميل', Role.staff),
    p('U-SD', 'دانة', Role.staff),
    p('AD-1', 'المدير', Role.admin),
  ];
  return DemoDb(
    accounts: [for (final x in profiles) DemoAccount(id: 'acc-${x.id}', displayName: x.fullName, profileId: x.id)],
    profiles: profiles,
    staff: const [
      StaffProfile(id: 'S-A', userId: 'U-SA', isActive: true),
      StaffProfile(id: 'S-B', userId: 'U-SB', isActive: true),
      StaffProfile(id: 'S-C', userId: 'U-SC', isActive: true),
      StaffProfile(id: 'S-D', userId: 'U-SD', isActive: false),
    ],
    services: const [
      Service(id: 'SV-A', name: 'أ', priceMinor: 1000000, isActive: true),
      Service(id: 'SV-B', name: 'ب', priceMinor: 2000050, isActive: true),
      Service(id: 'SV-OFF', name: 'معطلة', priceMinor: 500, isActive: false),
    ],
    staffServices: const [
      StaffService(staffId: 'S-A', serviceId: 'SV-A'),
      StaffService(staffId: 'S-A', serviceId: 'SV-OFF'),
      StaffService(staffId: 'S-B', serviceId: 'SV-A'),
      StaffService(staffId: 'S-B', serviceId: 'SV-B'),
      StaffService(staffId: 'S-D', serviceId: 'SV-A'),
    ],
    workingHours: [
      for (var d = 1; d <= 7; d++) ...[
        WorkingHours(id: 'wh-a$d', staffId: 'S-A', weekday: d, startMinute: 540, endMinute: 780),
        WorkingHours(id: 'wh-b$d', staffId: 'S-B', weekday: d, startMinute: 540, endMinute: 780),
        WorkingHours(id: 'wh-d$d', staffId: 'S-D', weekday: d, startMinute: 540, endMinute: 780),
      ],
    ],
    timeOff: [
      StaffTimeOff(id: 'to-1', staffId: 'S-A', startsAt: at(dayD, '11:00'), endsAt: at(dayD, '12:00'), reason: 'سري'),
    ],
    bookings: [],
    idCounter: 0,
  );
}

class Harness {
  Harness({DateTime? now, MemoryStore? store}) : clock = FixedClock(now ?? baseNow), store = store ?? MemoryStore() {
    ds = LocalFakeDataSource(store: this.store, clock: clock, faults: faults, seed: fixture);
  }
  final FixedClock clock;
  final MemoryStore store;
  final faults = FaultInjector();
  late LocalFakeDataSource ds;

  Future<void> as(String profileId) => ds.selectDemoAccount('acc-$profileId');

  /// يحاكي إعادة تشغيل التطبيق على نفس التخزين.
  LocalFakeDataSource restart() => ds = LocalFakeDataSource(store: store, clock: clock, faults: faults, seed: fixture);

  Future<Booking> book(
    String customer, {
    String service = 'SV-A',
    String staff = 'S-A',
    required DateTime start,
  }) async {
    await as(customer);
    return ds.createBooking(serviceId: service, staffId: staff, startsAt: start);
  }
}

Matcher throwsCode(ErrorCode code) => throwsA(isA<DataException>().having((e) => e.code, 'code', code));
