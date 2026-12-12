import 'dart:convert';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/repository.dart';
import 'package:attendx/core/reminders.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late AttendanceRepository repo;
  final now = DateTime(2027, 1, 5, 8);
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = AttendanceRepository(db);
  });
  tearDown(() async => db.close());
  Future<SemesterSnapshot> setup() async {
    await repo.createSemester('Test only', '2027-01-01', '2027-01-31');
    final t = (await repo.load(now)).term!;
    await repo.saveSubject(t.id, 'X1', 'Example course', 75);
    final s = (await repo.load(now)).subjects.single;
    await repo.addSlot(t, s.id, 2, 540, 600, 'A', t.startDay);
    await repo.addSlot(t, s.id, 2, 660, 720, 'B', t.startDay);
    return repo.load(now);
  }

  test(
    'early bulk present counts only when each class begins, undo respects corrections',
    () async {
      final d = await setup();
      final s = d.subjects.single;
      final ids = d.lectures.map((l) => l.id).toList();
      await expectLater(
        repo.markLecture(ids.first, 'present', now),
        throwsFormatException,
      );
      await expectLater(
        repo.markRemainingPresent(ids, now),
        throwsFormatException,
      );
      final changed = await repo.markRemainingPresent(
        ids,
        now,
        allowAdvance: true,
      );
      expect(changed, ids);
      var loaded = await repo.load(now);
      expect(loaded.stats(s).total, 0);
      expect(loaded.budget(s, now).future, 8);
      final atStart = DateTime(2027, 1, 5, 9);
      expect(loaded.stats(s, atStart).present, 1);
      await repo.markLecture(ids.first, 'absent', atStart);
      await repo.markLecture(ids.first, 'present', atStart);
      await repo.undoBulk(changed);
      loaded = await repo.load(atStart);
      expect(loaded.lectures.map((l) => l.status), ['present', 'pending']);
    },
  );
  test(
    'bulk marking only changes today, cancellation and extra update forecast',
    () async {
      final d = await setup();
      final s = d.subjects.single;
      await repo.addExtra(d.term!, s.id, '2027-01-04', 540, 600, '');
      final before = await repo.load(now);
      final today = before.lectures
          .where((l) => l.day == '2027-01-05')
          .toList();
      await repo.markLecture(today.first.id, 'cancelled', now);
      await repo.markRemainingPresent(
        before.lectures.map((l) => l.id).toList(),
        now,
        allowAdvance: true,
      );
      var after = await repo.load(now);
      expect(after.lectures.first.status, 'pending');
      expect(after.budget(s, now).future, 7);
      expect(after.budget(s, now).pending, 1);
      await repo.addHoliday(d.term!, '2027-01-12', 'Test suspension');
      after = await repo.load(now);
      expect(after.budget(s, now).future, 5);
      await repo.addExtra(d.term!, s.id, '2027-01-12', 780, 840, '');
      expect((await repo.load(now)).budget(s, now).future, 6);
    },
  );
  test(
    'slot edit preserves historical occurrences and changes future weekdays',
    () async {
      final d = await setup();
      final s = d.subjects.single;
      final later = DateTime(2027, 1, 6, 8);
      await repo.markLecture(d.lectures.first.id, 'present', later);
      await repo.editSlot(d.term!, d.slots.first, 4, 840, 900, 'C', later);
      final after = await repo.load(DateTime(2027, 1, 7, 16));
      expect(after.lectures.where((l) => l.day == '2027-01-05'), hasLength(2));
      expect(after.stats(s).present, 1);
      expect(
        after.lectures.where((l) => l.day == '2027-01-07').single.startMinute,
        840,
      );
    },
  );
  test(
    'notification plan suppresses cancelled class and all-marked daily reminder',
    () async {
      final d = await setup();
      await repo.markLecture(d.lectures.first.id, 'cancelled', now);
      await repo.markRemainingPresent(
        d.lectures.map((l) => l.id).toList(),
        now,
        allowAdvance: true,
      );
      final snapshot = await repo.load(now);
      final events = jsonDecode(reminderPlan(snapshot, now)) as List;
      expect(
        events.where((e) => (e['id'] as String).contains('/daily/2027-01-05')),
        isEmpty,
      );
      expect(
        events.where(
          (e) => (e['id'] as String).contains('/pre/1/2027-01-05/540/600'),
        ),
        isEmpty,
      );
      expect(
        events.where(
          (e) => (e['id'] as String).contains('/pre/1/2027-01-05/660/720'),
        ),
        hasLength(1),
      );
    },
  );
}
