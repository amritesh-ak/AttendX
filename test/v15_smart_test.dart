import 'dart:convert';
import 'package:attendx/core/backup.dart';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/repository.dart';
import 'package:attendx/core/reminders.dart';
import 'package:attendx/core/smart_advice.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2027, 1, 5, 8);
  late AppDatabase db;
  late AttendanceRepository repo;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = AttendanceRepository(db);
  });
  tearDown(() => db.close());
  Future<SemesterSnapshot> setup() async {
    await repo.createSemester('QA', '2027-01-01', '2027-01-31');
    final term = (await repo.load(now)).term!;
    await repo.saveSubject(term.id, 'QA1', 'Example', 75);
    final s = (await repo.load(now)).subjects.single;
    await repo.addSlot(term, s.id, 2, 540, 600, 'A', term.startDay);
    await repo.addSlot(term, s.id, 2, 660, 720, 'B', term.startDay);
    return repo.load(now);
  }

  test(
    'two same-subject classes cannot spend one shared safe bunk twice',
    () async {
      final d = await setup();
      final s = d.subjects.single;
      await repo.setBaseline(s.id, '2027-01-05', 16, 4, true, now);
      final data = await repo.load(now);
      expect(data.budget(s, now).effective, 1);
      expect(safeForLecture(data, s, data.lectures.first, now), isTrue);
      expect(safeForLecture(data, s, data.lectures.last, now), isFalse);
      expect(
        nextProjection(data.budget(s, now)).$2,
        closeTo(76.190476, 0.00001),
      );
    },
  );
  test('threshold display never rounds an unsafe value up to the target', () {
    expect(precisePercentage(74.996, 75), '<75%');
    expect(precisePercentage(75, 75), '75.0%');
    expect(precisePercentage(null, 75), 'N/A');
  });
  test(
    'bulk correction is atomic and undo restores mixed original statuses',
    () async {
      final d = await setup();
      final later = DateTime(2027, 1, 5, 13);
      final first = d.lectures.first, last = d.lectures.last;
      await repo.markLecture(first.id, 'absent', later);
      final token = await repo.correctSelected(
        {first.id: 'absent', last.id: 'pending'},
        'cancelled',
        later,
      );
      expect((await repo.load(later)).lectures.map((l) => l.status), [
        'cancelled',
        'cancelled',
      ]);
      await repo.undoCorrection(token);
      expect((await repo.load(later)).lectures.map((l) => l.status), [
        'absent',
        'pending',
      ]);
    },
  );
  test(
    'stale bulk selection and early absence are rejected without partial writes',
    () async {
      final d = await setup();
      final ids = {for (final l in d.lectures) l.id: l.status};
      await expectLater(
        repo.correctSelected(ids, 'absent', now),
        throwsFormatException,
      );
      await repo.markLecture(d.lectures.last.id, 'cancelled', now);
      await expectLater(
        repo.correctSelected(ids, 'cancelled', now),
        throwsFormatException,
      );
      expect((await repo.load(now)).lectures.map((l) => l.status), [
        'pending',
        'cancelled',
      ]);
    },
  );
  test('undo never overwrites later individual correction', () async {
    final d = await setup();
    final later = DateTime(2027, 1, 5, 13);
    final token = await repo.correctSelected(
      {for (final l in d.lectures) l.id: 'pending'},
      'present',
      later,
    );
    await repo.markLecture(d.lectures.first.id, 'absent', later);
    await repo.undoCorrection(token);
    expect((await repo.load(later)).lectures.map((l) => l.status), [
      'absent',
      'pending',
    ]);
  });
  test('future effective edit preserves classes before the cutover', () async {
    final d = await setup();
    await repo.editSlot(
      d.term!,
      d.slots.first,
      4,
      540,
      600,
      'C',
      now,
      effectiveDay: '2027-01-19',
    );
    final after = await repo.load(DateTime(2027, 1, 21, 14));
    expect(after.lectures.where((l) => l.day == '2027-01-12'), hasLength(2));
    expect(after.lectures.where((l) => l.day == '2027-01-19'), hasLength(1));
    expect(after.lectures.where((l) => l.day == '2027-01-21'), hasLength(1));
  });
  test(
    'semester extension changes forecast without changing existing rows',
    () async {
      final d = await setup();
      final s = d.subjects.single;
      expect(d.budget(s, now).future, 8);
      await repo.changeSemesterEnd(d.term!, '2027-02-07', now);
      final after = await repo.load(now);
      expect(after.budget(s, now).future, 10);
      expect(after.lectures.map((l) => l.id), d.lectures.map((l) => l.id));
    },
  );
  test(
    'special working day copies a weekday, without changing weekly slots',
    () async {
      final d = await setup();
      await repo.specialDay(d.term!, '2027-01-09', 2, now);
      final after = await repo.load(now);
      expect(after.slots, hasLength(2));
      expect(
        after.lectures.where((l) => l.day == '2027-01-09' && l.slotId == null),
        hasLength(2),
      );
      expect(after.budget(d.subjects.single, now).future, 10);
      await expectLater(
        repo.removeHoliday(after.holidays.single.id),
        throwsFormatException,
      );
    },
  );
  test('duplicate backup records are rejected before any restore', () async {
    await setup();
    final raw = jsonDecode(await BackupData.export(db)) as Map<String, dynamic>;
    final lectures = raw['lectures'] as List<dynamic>;
    lectures.add(lectures.first);
    expect(() => BackupData.parse(jsonEncode(raw)), throwsFormatException);
    expect((await repo.load(now)).lectures, hasLength(2));
  });
  test(
    'warning identity remains stable across days in same low-attendance episode',
    () async {
      final d = await setup();
      await repo.markLecture(
        d.lectures.first.id,
        'absent',
        DateTime(2027, 1, 5, 10),
      );
      final data = await repo.load(DateTime(2027, 1, 5, 10));
      String id(DateTime at) =>
          ((jsonDecode(reminderPlan(data, at)) as List).singleWhere(
                (e) => e['kind'] == 'low',
              )['id']
              as String);
      expect(id(DateTime(2027, 1, 5, 13)), id(DateTime(2027, 1, 6, 13)));
    },
  );
}
