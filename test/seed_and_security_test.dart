import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mawidi/data/models/models.dart';
import 'package:mawidi/data/source/seed.dart';
import 'package:mawidi/data/source/slot_engine.dart';

import 'helpers.dart';

void main() {
  test('seed: 9 أطباء بعيادات ومواقع، زبونان، مدير، وحجوزات تحترم القواعد', () {
    final db = buildSeed(baseNow, ct);
    final engine = SlotEngine(ct);
    expect(db.staff.length, 9);
    expect(db.staff.every((s) => s.clinic != null), isTrue);
    expect(db.profiles.where((p) => p.role == Role.customer).length, 2);
    expect(db.profiles.where((p) => p.role == Role.admin).length, 1);
    expect(db.bookings, isNotEmpty);

    final ids = db.bookings.map((b) => b.id).toSet();
    expect(ids.length, db.bookings.length);
    for (final b in db.bookings) {
      expect(engine.isOnGrid(db.workingHours, b.staffId, b.startsAt), isTrue, reason: b.id);
      expect(b.endsAt.difference(b.startsAt).inMinutes, 30);
      expect(db.staffServices.any((l) => l.staffId == b.staffId && l.serviceId == b.serviceId), isTrue);
      final clash = db.bookings.where(
        (o) =>
            o.id != b.id &&
            o.staffId == b.staffId &&
            o.status.blocksSlot &&
            b.status.blocksSlot &&
            o.overlaps(b.startsAt, b.endsAt),
      );
      expect(clash, isEmpty, reason: b.id);
    }
    // لا تداخل في فترات الدوام
    for (final h in db.workingHours) {
      final others = db.workingHours.where(
        (o) =>
            o.id != h.id &&
            o.staffId == h.staffId &&
            o.weekday == h.weekday &&
            SlotEngine.periodsOverlap(h.startMinute, h.endMinute, o.startMinute, o.endMinute),
      );
      expect(others, isEmpty);
    }
  });

  test('AC-SEC-12 (معدّل): لا Supabase ولا مفاتيح في التطبيق، والشبكة محصورة في عميل التحليل وعميل السيرفر', () {
    final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    final secrets = RegExp(r'supabase|sk-ant-|api[_-]?key|x-api-key|anthropic', caseSensitive: false);
    final network = RegExp(r'package:http/|dart:io|HttpClient');
    for (final f in files) {
      final src = f.readAsStringSync();
      expect(secrets.hasMatch(src), isFalse, reason: f.path);
      final path = f.path.replaceAll(r'\', '/');
      if (!path.endsWith('data/ai/symptom_ai.dart') && !path.contains('data/remote/')) {
        expect(network.hasMatch(src), isFalse, reason: f.path);
      }
    }
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(RegExp(r'supabase|dio:|anthropic', caseSensitive: false).hasMatch(pubspec), isFalse);
  });
}
