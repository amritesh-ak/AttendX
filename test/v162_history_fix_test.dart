import 'package:attendx/core/database.dart';
import 'package:attendx/core/repository.dart';
import 'package:attendx/features/earlier_attendance.dart';
import 'package:attendx/features/weekly_timetable.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 15, 12);
  late AttendanceRepository repo;
  late TermRow term;
  late SubjectRow subject;
  setUp(() async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    repo = AttendanceRepository(db);
    await repo.createSemester('QA', '2026-12-01', '2027-04-30');
    term = (await repo.load(now)).term!;
    await repo.saveSubject(term.id, 'QA101', 'Maths', 75);
    subject = (await repo.load(now)).subjects.single;
  });

  test(
    'backfill schedule with totals preserves attendance and excludes holidays',
    () async {
      await repo.addSlot(term, subject.id, 2, 540, 600, 'A', '2026-12-15');
      await repo.setBaseline(subject.id, '2026-12-15', 5, 2, true, now);
      var data = await repo.load(now);
      final today = data.lectures.single;
      await repo.markLecture(today.id, 'present', now);
      await repo.addHoliday(term, '2026-12-01', 'Holiday', now: now);
      data = await repo.load(now);
      final before = data.stats(subject, now).percentage;
      final remaining = data.remainingCount(subject.id, now);
      expect(timetableForDay(data, DateTime(2026, 12, 8)), isEmpty);
      await repo.extendSlotHistory(term, data.slots.single, term.startDay, now);
      data = await repo.load(now);
      expect(data.preferences[subject.id]!.priorPresent, 5);
      expect(data.preferences[subject.id]!.priorAbsent, 2);
      expect(data.lectures.single.id, today.id);
      expect(data.lectures.single.status, 'present');
      expect(data.stats(subject, now).percentage, before);
      expect(data.remainingCount(subject.id, now), remaining);
      expect(earlierScheduledDates(data, subject, '2026-12-15'), {
        '2026-12-08': 1,
      });
      expect(
        timetableForDay(data, DateTime(2026, 12, 8)).single.status,
        'earlier schedule',
      );
      expect(timetableForDay(data, DateTime(2026, 12, 1)), isEmpty);
    },
  );

  test(
    'explicit backfill without totals generates pending records once',
    () async {
      await repo.addSlot(term, subject.id, 2, 540, 600, '', '2026-12-15');
      var data = await repo.load(now);
      await repo.markLecture(data.lectures.single.id, 'present', now);
      await repo.extendSlotHistory(term, data.slots.single, term.startDay, now);
      data = await repo.load(now);
      expect(data.lectures.map((r) => r.day), [
        '2026-12-01',
        '2026-12-08',
        '2026-12-15',
      ]);
      expect(data.lectures.map((r) => r.status), [
        'pending',
        'pending',
        'present',
      ]);
      expect((await repo.load(now)).lectures.length, 3);
    },
  );

  test('overlapping historical record blocks extension atomically', () async {
    await repo.addSlot(term, subject.id, 2, 540, 600, '', '2026-12-15');
    await repo.addExtra(term, subject.id, '2026-12-08', 550, 610, '', now: now);
    final data = await repo.load(now);
    await expectLater(
      repo.extendSlotHistory(term, data.slots.single, term.startDay, now),
      throwsFormatException,
    );
    final after = await repo.load(now);
    expect(after.slots.single.effectiveDay, '2026-12-15');
    expect(after.lectures.length, data.lectures.length);
  });
}
