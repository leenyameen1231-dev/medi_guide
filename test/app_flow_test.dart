import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:mawidi/app/di.dart';
import 'package:mawidi/core/clock.dart';
import 'package:mawidi/data/models/models.dart';
import 'package:mawidi/data/storage/storage.dart';
import 'package:mawidi/features/my_bookings/my_bookings_controller.dart';
import 'package:mawidi/main.dart';

import 'helpers.dart';

Future<void> settle(WidgetTester t, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }
}

/// ينقر نصاً بعد تمريره إلى الشاشة إن لزم.
Future<void> tapText(WidgetTester t, String text, {bool last = false, int frames = 12}) async {
  var f = find.text(text);
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(f, 150, scrollable: find.byType(Scrollable).first);
  }
  f = last ? find.text(text).last : find.text(text).first;
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await settle(t, frames);
}

void main() {
  late MemoryStore store;
  late FixedClock clock;

  setUp(() {
    Get.reset();
    store = MemoryStore();
    clock = FixedClock(baseNow);
    registerDependencies(store: store, clock: clock);
  });

  Future<void> boot(WidgetTester t) async {
    t.view.physicalSize = const Size(1080, 4800);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MawidiApp());
    await settle(t);
  }

  testWidgets('AC-DEMO-01/04 + AC-BOOK-01: زائر ← اختيار مراجع ← حجز ← يظهر في مواعيدي', (t) async {
    await t.runAsync(() async {
      await boot(t);
      expect(find.text('أهلاً بك في Med Guide'), findsOneWidget);

      // الزائر يتصفح الكتالوج ولا يحجز
      await tapText(t, 'تصفح كزائر دون تسجيل');
      expect(find.text('كشفية عامة'), findsWidgets);
      await tapText(t, 'احجز موعداً');
      expect(find.text('الحجز يتطلب حساباً'), findsOneWidget);
      await tapText(t, 'اختيار حساب');

      // دخول كمراجع
      await tapText(t, 'سارة الخطيب', frames: 20);
      expect(find.text('مواعيدي'), findsWidgets);

      // بدء الحجز
      await tapText(t, 'احجز موعداً');
      await tapText(t, 'كشفية عامة', last: true);
      await tapText(t, 'د. أحمد الحسن', last: true, frames: 30);

      // اختيار أول خانة متاحة
      final chip = find.byType(ChoiceChip).first;
      await t.ensureVisible(chip);
      await t.tap(chip);
      await settle(t);
      await t.tap(find.textContaining('متابعة'));
      await settle(t);
      expect(find.text('مراجعة الحجز'), findsOneWidget);
      await tapText(t, 'تأكيد الحجز', frames: 20);
      expect(find.text('تم تأكيد موعدك!'), findsOneWidget);

      await tapText(t, 'عرض مواعيدي', frames: 20);
      final c = Get.find<MyBookingsController>();
      final mine = c.state.value.data!;
      expect(mine.where((v) => v.status == BookingStatus.confirmed && v.booking.createdAt == clock.now()).length, 1);
    });
  });

  testWidgets('AC-DEMO-01 تبديل الحساب لا يسرب حالة الحساب السابق', (t) async {
    await t.runAsync(() async {
      await boot(t);
      await tapText(t, 'سارة الخطيب', frames: 20);
      final first = Get.find<MyBookingsController>();
      await first.load();
      final saraIds = first.state.value.data!.map((v) => v.booking.customerId).toSet();
      expect(saraIds, {'u-c-a'});

      await tapText(t, 'حسابي');
      await tapText(t, 'تبديل الحساب');
      await tapText(t, 'محمد العلي', frames: 20);
      final second = Get.find<MyBookingsController>();
      expect(identical(first, second), isFalse);
      await second.load();
      expect(second.state.value.data!.map((v) => v.booking.customerId).toSet(), {'u-c-b'});
    });
  });

  testWidgets('AC-UX-02 فشل القراءة يعرض Error ثم تنجح إعادة المحاولة', (t) async {
    await t.runAsync(() async {
      await boot(t);
      await tapText(t, 'سارة الخطيب', frames: 20);
      final c = Get.find<MyBookingsController>();
      Get.find<FaultInjector>().failReads = true;
      await c.load();
      await settle(t);
      await tapText(t, 'مواعيدي', last: true);
      expect(find.text('إعادة المحاولة'), findsWidgets);
      Get.find<FaultInjector>().failReads = false;
      await tapText(t, 'إعادة المحاولة', frames: 20);
      expect(c.state.value.hasData, isTrue);
      expect(find.text('حدث خطأ'), findsNothing);
    });
  });
}
