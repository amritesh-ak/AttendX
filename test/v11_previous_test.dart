import 'package:attendx/core/database.dart';
import 'package:attendx/core/repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late AttendanceRepository repo;
  final now = DateTime(2027, 1, 15, 12);
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = AttendanceRepository(db);
  });
  tearDown(() => db.close());

  Future<SemesterSnapshot> setup() async {
    await repo.createSemester('New', '2027-01-01', '2027-01-31');
    final term = (await repo.load(now)).term!;
    await repo.saveSubject(term.id, 'A', 'Course A', 75);
    await repo.saveSubject(term.id, 'B', 'Course B', 75);
    final subjects = (await repo.load(now)).subjects;
    for (final subject in subjects) {
      await repo.addSlot(term, subject.id, 1, 540, 600, '', term.startDay);
      await repo.addSlot(term, subject.id, 3, 660, 720, '', term.startDay);
      await repo.addSlot(term, subject.id, 5, 780, 840, '', term.startDay);
    }
    await repo.addExtra(term, subjects.first.id, '2027-01-16', 540, 600, '');
    return repo.load(now);
  }

  test(
    'previous bulk excludes today, future, archived semester and marked exceptions',
    () async {
      await repo.createSemester('Old', '2026-12-01', '2026-12-31');
      final old = (await repo.load(now)).term!;
      await repo.saveSubject(old.id, 'A', 'Old course', 75);
      final oldSubject = (await repo.load(now)).subjects.single;
      await repo.addExtra(old, oldSubject.id, '2026-12-10', 540, 600, '');
      final oldId = (await repo.load(now)).lectures.single.id;
      final data = await setup();
      final a = data.subjects.first;
      final aRows = data.previousPending(now, subjectId: a.id);
      await repo.markLecture(aRows[0].id, 'absent', now);
      await repo.markLecture(aRows[1].id, 'cancelled', now);
      await repo.markLecture(aRows[2].id, 'present', now);
      final changed = await repo.markPreviousPresent([
        ...data.forSubject(a.id).map((l) => l.id),
        oldId,
      ], now);
      expect(changed.toSet(), aRows.skip(3).map((l) => l.id).toSet());
      var after = await repo.load(now);
      expect(after.previousPending(now, subjectId: a.id), isEmpty);
      expect(
        after.previousPending(now, subjectId: data.subjects.last.id),
        isNotEmpty,
      );
      expect(
        after
            .forSubject(a.id)
            .where((l) => l.day.compareTo('2027-01-15') >= 0)
            .every((l) => l.status == 'pending'),
        isTrue,
      );
      expect(
        after.forSubject(a.id).firstWhere((l) => l.id == aRows[0].id).status,
        'absent',
      );
      expect(
        after.forSubject(a.id).firstWhere((l) => l.id == aRows[1].id).status,
        'cancelled',
      );
      await repo.markLecture(changed.first, 'absent', now);
      await repo.undoBulk(changed);
      after = await repo.load(now);
      expect(
        after.forSubject(a.id).firstWhere((l) => l.id == changed.first).status,
        'absent',
      );
      expect(
        after.forSubject(a.id).firstWhere((l) => l.id == aRows[2].id).status,
        'present',
      );
      expect(
        after.previousPending(now, subjectId: a.id).map((l) => l.id).toSet(),
        changed.skip(1).toSet(),
      );
      await repo.activateSemester(old.id);
      expect((await repo.load(now)).lectures.single.status, 'pending');
    },
  );

  test(
    'global previous bulk updates each subject and undo restores only latest batch',
    () async {
      final data = await setup();
      final old = data.previousPending(now);
      final first = await repo.markPreviousPresent([old.first.id], now);
      final second = await repo.markPreviousPresent(
        old.map((l) => l.id).toList(),
        now,
      );
      expect(second, isNot(contains(old.first.id)));
      await repo.undoBulk(first);
      expect((await repo.load(now)).previousPending(now), isEmpty);
      await repo.undoBulk(second);
      final after = await repo.load(now);
      expect(
        after.previousPending(now).map((l) => l.id).toSet(),
        old.skip(1).map((l) => l.id).toSet(),
      );
      expect(
        after.lectures.firstWhere((l) => l.id == old.first.id).status,
        'present',
      );
    },
  );
}
