import '../../core/center_time.dart';
import '../models/models.dart';
import 'slot_engine.dart';

/// بيانات التجربة الأولية: مركز واحد، زبونان، أربعة أطباء، مدير (D-03).
DemoDb buildSeed(DateTime nowUtc, CenterTime time) {
  final created = nowUtc.subtract(const Duration(days: 60));

  Profile p(String id, String name, Role role, {String? phone, String? email}) =>
      Profile(id: id, fullName: name, role: role, createdAt: created, phone: phone, email: email);

  final profiles = [
    p('u-c-a', 'سارة الخطيب', Role.customer, phone: '0944 111 222', email: 'sara@example.test'),
    p('u-c-b', 'محمد العلي', Role.customer, phone: '0933 555 777', email: 'mohammad@example.test'),
    p('u-s-a', 'د. أحمد الحسن', Role.staff),
    p('u-s-b', 'د. ليلى منصور', Role.staff),
    p('u-s-c', 'د. يوسف قاسم', Role.staff),
    p('u-s-d', 'د. رنا الشامي', Role.staff),
    p('u-s-e', 'د. سامر الحلبي', Role.staff),
    p('u-s-f', 'د. هبة العمر', Role.staff),
    p('u-s-g', 'د. مازن الخوري', Role.staff),
    p('u-s-h', 'د. نور الدين ياسين', Role.staff),
    p('u-s-i', 'د. لينا حداد', Role.staff),
    p('u-ad-1', 'خالد السيد', Role.admin),
  ];

  final accounts = [
    for (final pr in profiles) DemoAccount(id: 'acc-${pr.id.substring(2)}', displayName: pr.fullName, profileId: pr.id),
  ];

  final staff = [
    for (final e in seedDoctorProfiles.entries)
      StaffProfile(
        id: e.key,
        userId: 'u-s-${e.key.substring(3)}',
        isActive: true,
        title: e.value.title,
        specialty: e.value.specialty,
        clinic: e.value.clinic,
      ),
  ];

  final services = const [
    Service(
      id: 'sv-general',
      name: 'كشفية عامة',
      description: 'فحص سريري شامل وتشخيص ووصفة',
      priceMinor: 5000000,
      isActive: true,
    ),
    Service(
      id: 'sv-followup',
      name: 'مراجعة',
      description: 'متابعة حالة سابقة خلال شهر',
      priceMinor: 2500000,
      isActive: true,
    ),
    Service(
      id: 'sv-dental',
      name: 'فحص وتنظيف أسنان',
      description: 'فحص دوري وتنظيف جير',
      priceMinor: 7500000,
      isActive: true,
    ),
    Service(
      id: 'sv-peds',
      name: 'كشفية أطفال',
      description: 'فحص نمو ولقاحات واستشارة',
      priceMinor: 6000000,
      isActive: true,
    ),
    Service(
      id: 'sv-derm',
      name: 'استشارة جلدية',
      description: 'تشخيص الأمراض الجلدية والعناية بالبشرة',
      priceMinor: 7000000,
      isActive: true,
    ),
    Service(
      id: 'sv-cardio',
      name: 'استشارة قلبية',
      description: 'فحص القلب والضغط وتخطيط عند الحاجة',
      priceMinor: 8000000,
      isActive: true,
    ),
    Service(
      id: 'sv-ent',
      name: 'فحص أنف وأذن وحنجرة',
      description: 'التهابات الأذن والجيوب والحلق والسمع',
      priceMinor: 6500000,
      isActive: true,
    ),
    Service(
      id: 'sv-eye',
      name: 'فحص عيون ونظر',
      description: 'قياس النظر وفحص قاع العين والتهابات العين',
      priceMinor: 6000000,
      isActive: true,
    ),
    Service(
      id: 'sv-ortho',
      name: 'استشارة عظمية',
      description: 'آلام المفاصل والظهر والإصابات الرياضية',
      priceMinor: 7000000,
      isActive: true,
    ),
    Service(id: 'sv-ecg', name: 'تخطيط قلب', description: 'متوقفة مؤقتاً', priceMinor: 4000000, isActive: false),
  ];

  final links = const [
    StaffService(staffId: 'st-a', serviceId: 'sv-general'),
    StaffService(staffId: 'st-a', serviceId: 'sv-followup'),
    StaffService(staffId: 'st-a', serviceId: 'sv-ecg'),
    StaffService(staffId: 'st-b', serviceId: 'sv-dental'),
    StaffService(staffId: 'st-b', serviceId: 'sv-followup'),
    StaffService(staffId: 'st-c', serviceId: 'sv-peds'),
    StaffService(staffId: 'st-c', serviceId: 'sv-general'),
    StaffService(staffId: 'st-c', serviceId: 'sv-followup'),
    StaffService(staffId: 'st-d', serviceId: 'sv-derm'),
    StaffService(staffId: 'st-d', serviceId: 'sv-followup'),
    StaffService(staffId: 'st-e', serviceId: 'sv-cardio'),
    StaffService(staffId: 'st-e', serviceId: 'sv-ecg'),
    StaffService(staffId: 'st-e', serviceId: 'sv-followup'),
    StaffService(staffId: 'st-f', serviceId: 'sv-ent'),
    StaffService(staffId: 'st-f', serviceId: 'sv-followup'),
    StaffService(staffId: 'st-g', serviceId: 'sv-eye'),
    StaffService(staffId: 'st-g', serviceId: 'sv-followup'),
    StaffService(staffId: 'st-h', serviceId: 'sv-ortho'),
    StaffService(staffId: 'st-h', serviceId: 'sv-followup'),
    StaffService(staffId: 'st-i', serviceId: 'sv-general'),
    StaffService(staffId: 'st-i', serviceId: 'sv-followup'),
  ];

  var hid = 0;
  WorkingHours wh(String staffId, int day, String s, String e) => WorkingHours(
    id: 'wh-${(++hid).toString().padLeft(3, '0')}',
    staffId: staffId,
    weekday: day,
    startMinute: parseMinute(s)!,
    endMinute: parseMinute(e)!,
  );

  // أيام العمل في سوريا: الأحد (7) إلى الخميس (4)، والسبت لبعض الأطباء.
  const sunThu = [7, 1, 2, 3, 4];
  final hours = <WorkingHours>[
    for (final d in sunThu) ...[wh('st-a', d, '09:00', '13:00'), wh('st-a', d, '16:00', '19:00')],
    for (final d in sunThu) wh('st-b', d, '10:00', '15:00'),
    wh('st-b', 6, '10:00', '13:00'),
    for (final d in const [7, 1, 2, 3]) wh('st-c', d, '09:30', '14:00'),
    for (final d in const [1, 3, 4]) wh('st-d', d, '12:00', '18:00'),
    wh('st-d', 6, '09:00', '12:00'),
    for (final d in sunThu) wh('st-e', d, '10:00', '14:00'),
    for (final d in const [1, 2, 3, 4]) wh('st-f', d, '15:00', '20:00'),
    for (final d in const [7, 2, 4]) wh('st-g', d, '09:00', '13:00'),
    wh('st-g', 6, '10:00', '14:00'),
    for (final d in const [7, 1, 2, 3]) wh('st-h', d, '16:00', '20:00'),
    for (final d in const [6, 7, 1, 2, 3, 4]) ...[wh('st-i', d, '09:00', '12:00'), wh('st-i', d, '17:00', '20:00')],
  ];

  final today = time.today(nowUtc);
  final offDay = today.addDays(7);
  final timeOff = [
    StaffTimeOff(
      id: 'to-001',
      staffId: 'st-b',
      startsAt: time.startOfDayUtc(offDay),
      endsAt: time.startOfDayUtc(offDay.addDays(2)),
      reason: 'مؤتمر طب الأسنان',
    ),
  ];

  final db = DemoDb(
    accounts: accounts,
    profiles: profiles,
    staff: staff.toList(),
    services: services.toList(),
    staffServices: links.toList(),
    workingHours: hours,
    timeOff: timeOff,
    bookings: [],
    idCounter: 100,
  );

  _seedBookings(db, nowUtc, time);
  return db;
}

/// حجوزات تاريخية وقادمة تحترم كل القواعد — لإحصاءات وعرض واقعي.
void _seedBookings(DemoDb db, DateTime nowUtc, CenterTime time) {
  final engine = SlotEngine(time);
  final today = time.today(nowUtc);

  Booking? place(String customer, String staffId, String serviceId, LocalDate from, {int nth = 0, bool past = false}) {
    for (var i = 0; i < 14; i++) {
      final date = past ? from.addDays(-i) : from.addDays(i);
      final slots = engine.grid(db.workingHours, staffId, date).where((s) {
        if (past ? !s.endsAt.isBefore(nowUtc) : !s.startsAt.isAfter(nowUtc)) return false;
        if (db.timeOff.any((t) => t.staffId == staffId && t.overlaps(s.startsAt, s.endsAt))) return false;
        return !db.bookings.any((b) => b.staffId == staffId && b.status.blocksSlot && b.overlaps(s.startsAt, s.endsAt));
      }).toList();
      if (slots.length <= nth) continue;
      final s = slots[nth];
      final service = db.services.firstWhere((x) => x.id == serviceId);
      final b = Booking(
        id: db.nextId('bk'),
        customerId: customer,
        staffId: staffId,
        serviceId: serviceId,
        startsAt: s.startsAt,
        endsAt: s.endsAt,
        status: BookingStatus.confirmed,
        priceAtBooking: service.priceMinor,
        currencyAtBooking: service.currencyCode,
        createdAt: s.startsAt.subtract(const Duration(days: 3)),
      );
      db.bookings.add(b);
      return b;
    }
    return null;
  }

  void replace(Booking? b, Booking Function(Booking) f) {
    if (b == null) return;
    final i = db.bookings.indexWhere((x) => x.id == b.id);
    db.bookings[i] = f(b);
  }

  // سابقة مكتملة
  final pastDays = [today.addDays(-2), today.addDays(-5), today.addDays(-9), today.addDays(-14)];
  for (final d in pastDays) {
    final b1 = place('u-c-a', 'st-a', 'sv-general', d, past: true, nth: 1);
    replace(b1, (b) => b.complete(by: 'u-s-a', at: b.endsAt.add(const Duration(minutes: 5))));
    final b2 = place('u-c-b', 'st-c', 'sv-peds', d, past: true, nth: 2);
    replace(b2, (b) => b.complete(by: 'u-s-c', at: b.endsAt.add(const Duration(minutes: 10))));
  }
  final b3 = place('u-c-b', 'st-d', 'sv-derm', today.addDays(-3), past: true);
  replace(b3, (b) => b.complete(by: 'u-s-d', at: b.endsAt));

  // سابقة ملغاة
  final c1 = place('u-c-a', 'st-b', 'sv-dental', today.addDays(-6), past: true, nth: 3);
  replace(c1, (b) => b.cancel(by: 'u-c-a', at: b.startsAt.subtract(const Duration(days: 1)), reason: 'ظرف عائلي'));

  // سابقة مؤكدة لم تُكمل بعد — يستطيع الطبيب/المدير إكمالها
  place('u-c-b', 'st-a', 'sv-followup', today.addDays(-1), past: true, nth: 4);

  // قادمة مؤكدة
  place('u-c-a', 'st-a', 'sv-general', today.addDays(1), nth: 2);
  place('u-c-a', 'st-d', 'sv-derm', today.addDays(4), nth: 1);
  place('u-c-b', 'st-b', 'sv-dental', today.addDays(2), nth: 0);
  place('u-c-b', 'st-c', 'sv-peds', today.addDays(3), nth: 3);
}

class SeedDoctor {
  const SeedDoctor(this.title, this.specialty, this.clinic);
  final String title;
  final String specialty;
  final ClinicLocation clinic;
}

/// بيانات الأطباء الافتراضية: الاختصاص وموقع العيادة في دمشق.
/// تُستخدم في seed وفي ترقية البيانات المحفوظة من الإصدار 1.
const seedDoctorProfiles = <String, SeedDoctor>{
  'st-a': SeedDoctor(
    'طب عام وباطنية',
    'general',
    ClinicLocation(
      name: 'عيادة د. أحمد الحسن',
      address: 'دمشق — المالكي، شارع عبد المنعم رياض',
      lat: 33.5235,
      lng: 36.2830,
    ),
  ),
  'st-b': SeedDoctor(
    'طب الأسنان',
    'dental',
    ClinicLocation(name: 'مركز ابتسامة لطب الأسنان', address: 'دمشق — المزة، فيلات غربية', lat: 33.5040, lng: 36.2560),
  ),
  'st-c': SeedDoctor(
    'طب الأطفال',
    'pediatrics',
    ClinicLocation(name: 'عيادة الطفل السليم', address: 'دمشق — أبو رمانة، شارع الجلاء', lat: 33.5180, lng: 36.2870),
  ),
  'st-d': SeedDoctor(
    'الأمراض الجلدية',
    'dermatology',
    ClinicLocation(name: 'عيادة د. رنا الشامي للجلدية', address: 'دمشق — الشعلان', lat: 33.5160, lng: 36.2930),
  ),
  'st-e': SeedDoctor(
    'أمراض القلب',
    'cardiology',
    ClinicLocation(
      name: 'عيادة القلب التخصصية',
      address: 'دمشق — البرامكة، قرب المشفى الوطني',
      lat: 33.5080,
      lng: 36.2880,
    ),
  ),
  'st-f': SeedDoctor(
    'أنف وأذن وحنجرة',
    'ent',
    ClinicLocation(name: 'عيادة د. هبة العمر', address: 'دمشق — المزة، أوتوستراد المزة', lat: 33.5005, lng: 36.2490),
  ),
  'st-g': SeedDoctor(
    'طب العيون',
    'ophthalmology',
    ClinicLocation(name: 'مركز النور لطب العيون', address: 'دمشق — باب توما', lat: 33.5130, lng: 36.3170),
  ),
  'st-h': SeedDoctor(
    'العظمية والمفاصل',
    'orthopedics',
    ClinicLocation(name: 'عيادة د. نور الدين ياسين', address: 'دمشق — كفرسوسة', lat: 33.4950, lng: 36.2730),
  ),
  'st-i': SeedDoctor(
    'طب عام وطب الأسرة',
    'general',
    ClinicLocation(name: 'عيادة الأسرة', address: 'ريف دمشق — جرمانا، الساحة الرئيسية', lat: 33.4870, lng: 36.3460),
  ),
};
