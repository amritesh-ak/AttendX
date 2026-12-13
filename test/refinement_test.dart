import 'dart:convert';
import 'dart:io';
import 'package:attendx/core/backup.dart';
import 'package:attendx/core/catalog.dart';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/import_data.dart';
import 'package:attendx/core/planning.dart';
import 'package:attendx/core/repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 11, 12);
  late AppDatabase db;
  var fixtureClosed = false;
  late AttendanceRepository repo;
  setUp(() {
    fixtureClosed = false;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = AttendanceRepository(db);
  });
  tearDown(() async {
    if (!fixtureClosed) {
      await db.close();
    }
  });

  Future<SemesterSnapshot> setup() async {
    await repo.createSemester('Refinement test', '2026-12-01', '2026-12-31');
    final term = (await repo.load(now)).term!;
    await repo.saveSubject(term.id, 'TEST1', 'Example', 75);
    return repo.load(now);
  }

  test(
    'historical totals replace earlier pending recurring records only',
    () async {
      final data = await setup();
      final s = data.subjects.single;
      await repo.addSlot(data.term!, s.id, 5, 540, 600, '', '2026-12-01');
      expect((await repo.load(now)).lectures, hasLength(2));
      await repo.setBaseline(s.id, '2026-12-11', 18, 2, true, now);
      var snapshot = await repo.load(now);
      expect(snapshot.lectures.single.day, '2026-12-11');
      expect(snapshot.stats(s).present, 18);
      expect(snapshot.stats(s).total, 20);
      await repo.markLecture(snapshot.lectures.single.id, 'present', now);
      snapshot = await repo.load(now);
      expect(snapshot.stats(s).present, 19);
      expect(snapshot.stats(s).total, 21);
      await expectLater(
        repo.setBaseline(s.id, '2026-12-10', 17, 2, true, now),
        throwsFormatException,
      );
    },
  );

  test('unknown history withholds advice until corrected', () async {
    final data = await setup();
    final s = data.subjects.single;
    await repo.setBaseline(s.id, '2026-12-11', 0, 0, false, now);
    await repo.addExtra(data.term!, s.id, '2026-12-11', 780, 840, '');
    var snapshot = await repo.load(now);
    expect(snapshot.historyKnown(s.id), isFalse);
    expect(snapshot.advice(s, now), BunkAdvice.unresolved);
    await repo.setBaseline(s.id, '2026-12-11', 18, 2, true, now);
    snapshot = await repo.load(now);
    expect(snapshot.advice(s, now), BunkAdvice.safe);
    await repo.setTarget(s.id, 90);
    snapshot = await repo.load(now);
    expect(snapshot.target(s), 90);
    expect(
      snapshot.advice(s, now),
      BunkAdvice.safe,
    ); // legacy target no longer controls advice
    expect(snapshot.stats(s).threshold, 75);
  });

  test('bulk baseline transaction does not discard marked lectures', () async {
    final data = await setup();
    final s = data.subjects.single;
    await repo.saveSubject(data.term!.id, 'TEST2', 'Second', 75);
    final second = (await repo.load(now)).subjects.last;
    await repo.addExtra(data.term!, second.id, '2026-12-10', 540, 600, '');
    final existing = (await repo.load(now)).lectures.single;
    await repo.markLecture(existing.id, 'present', now);
    await expectLater(
      repo.setBaselines('2026-12-11', {
        s.id: (18, 2, true),
        second.id: (4, 0, true),
      }, now),
      throwsFormatException,
    );
    final result = await repo.load(now);
    expect(result.preferences, isEmpty);
    expect(result.stats(second).present, 1);
  });

  test('bulk attendance respects exceptions, cutoff and undo', () async {
    final data = await setup();
    final s = data.subjects.single;
    for (final start in [480, 540, 600, 780]) {
      await repo.addExtra(
        data.term!,
        s.id,
        '2026-12-11',
        start,
        start + 60,
        '',
      );
    }
    final rows = (await repo.load(now)).lectures;
    await repo.markLecture(rows[0].id, 'absent', now);
    await repo.markLecture(rows[1].id, 'cancelled', now);
    final changed = await repo.markRemainingPresent(
      rows.map((l) => l.id).toList(),
      now,
      allowAdvance: true,
    );
    expect(changed, [rows[2].id]);
    expect((await repo.load(now)).lectures.map((l) => l.status), [
      'absent',
      'cancelled',
      'present',
      'pending',
    ]);
    await repo.undoBulk(changed);
    expect((await repo.load(now)).lectures.map((l) => l.status), [
      'absent',
      'cancelled',
      'pending',
      'pending',
    ]);
  });

  test(
    'future projection excludes holidays and cancelled occurrences, includes extras',
    () async {
      final data = await setup();
      final s = data.subjects.single;
      await repo.setBaseline(s.id, '2026-12-11', 18, 2, true, now);
      await repo.addSlot(data.term!, s.id, 5, 780, 840, '', '2026-12-01');
      final current = await repo.load(now);
      await repo.markLecture(current.lectures.single.id, 'cancelled', now);
      await repo.addHoliday(data.term!, '2026-12-18', 'Holiday');
      await repo.addExtra(data.term!, s.id, '2026-12-18', 900, 960, 'Lab');
      final snapshot = await repo.load(now);
      final future = futureClasses(snapshot, now, '2026-12-25');
      expect(future.map((l) => l.day), ['2026-12-18', '2026-12-25']);
      final forecast = simulateAbsence(
        snapshot,
        now,
        '2026-12-25',
        '2026-12-25',
      ).single;
      expect(forecast.attended, 1);
      expect(forecast.missed, 1);
      expect(forecast.after, closeTo(19 * 100 / 22, 0.000001));
      expect((await repo.load(now)).stats(s).present, 18);
    },
  );

  test(
    'move a future recurring class, preserve original cancellation',
    () async {
      final data = await setup();
      final s = data.subjects.single;
      await repo.addSlot(data.term!, s.id, 5, 780, 840, 'Old', '2026-12-01');
      await repo.moveRecurring(
        data.term!,
        s.id,
        '2026-12-18',
        780,
        840,
        '2026-12-19',
        780,
        840,
        'New',
        now,
      );
      final snapshot = await repo.load(now);
      expect(
        snapshot.lectures.where((l) => l.day == '2026-12-18').single.status,
        'cancelled',
      );
      expect(futureClasses(snapshot, now, '2026-12-19').map((l) => l.day), [
        '2026-12-11',
        '2026-12-19',
      ]);
      final later = await repo.load(DateTime(2026, 12, 19, 16));
      expect(later.lectures.where((l) => l.day == '2026-12-18'), hasLength(1));
    },
  );

  test(
    'active timetable update preserves marked history and personal requirements',
    () async {
      final data = await setup();
      final s = data.subjects.single;
      await repo.addSlot(data.term!, s.id, 5, 540, 600, '', '2026-12-01');
      final before = await repo.load(now);
      await repo.markLecture(before.lectures.first.id, 'present', now);
      final input = TimetableImport.parse(
        '{"version":1,"semester":"Update","start":"2026-12-01","end":"2026-12-31","subjects":[{"code":"TEST1","name":"Example","threshold":90}],"slots":[{"code":"TEST1","weekday":5,"start":"11:00","end":"12:00"}]}',
      );
      await repo.updateTimetable(input, now);
      final after = await repo.load(DateTime(2026, 12, 18, 12));
      expect(after.stats(after.subjects.single).present, 1);
      expect(after.subjects.single.threshold, 75);
      expect(
        after.lectures.where((l) => l.day == '2026-12-18').single.startMinute,
        660,
      );
      expect(
        after.lectures.where((l) => l.day == '2026-12-11').single.startMinute,
        540,
      );
    },
  );

  test(
    'backup roundtrip includes baselines, terms and lecture statuses',
    () async {
      final data = await setup();
      final s = data.subjects.single;
      await repo.setBaseline(s.id, '2026-12-11', 18, 2, true, now);
      await repo.setTarget(s.id, 85);
      await repo.addExtra(data.term!, s.id, '2026-12-11', 540, 600, '');
      await repo.markLecture(
        (await repo.load(now)).lectures.single.id,
        'absent',
        now,
      );
      final raw = await BackupData.export(db);
      final backup = BackupData.parse(raw);
      await repo.createSemester('Other', '2027-01-01', '2027-05-01');
      await backup.restore(db);
      final restored = await repo.load(now);
      expect(restored.terms, hasLength(1));
      expect(restored.stats(restored.subjects.single).absent, 3);
      expect(restored.target(restored.subjects.single), 85);
      expect(restored.lectures.single.status, 'absent');
    },
  );

  test('invalid backup restore is atomic', () async {
    final data = await setup();
    final raw = jsonDecode(await BackupData.export(db)) as Map<String, dynamic>;
    final subjects = raw['subjects'] as List;
    subjects.add(Map<String, dynamic>.from(subjects.first as Map)..['id'] = 99);
    // V1.5 rejects duplicate subject identities during parsing, before restore.
    final before = await BackupData.export(db);
    expect(() => BackupData.parse(jsonEncode(raw)), throwsFormatException);
    expect(await BackupData.export(db), before);

    // Also exercise the restore entry point with an invalid in-memory object.
    // It must reject before changing any table, even if parsing was bypassed.
    final valid = BackupData.parse(before);
    final invalid = BackupData(
      valid.terms,
      [
        ...valid.subjects,
        SubjectRow.fromJson(Map<String, dynamic>.from(subjects.last as Map)),
      ],
      valid.slots,
      valid.lectures,
      valid.holidays,
      valid.preferences,
    );
    await expectLater(invalid.restore(db), throwsFormatException);
    expect(await BackupData.export(db), before);
    expect((await repo.load(now)).subjects.single.id, data.subjects.single.id);
  });

  test('catalog validates HTTPS and supports section labels', () {
    final entries = parseCatalog(
      '{"version":1,"timetables":[{"branch":"Mining","semester":6,"section":"Lab A","url":"https://example.invalid/timetable.json"}]}',
    );
    expect(entries.single.label, 'Mining · Semester 6 · Lab A');
    expect(
      () => parseCatalog(
        '{"version":1,"timetables":[{"branch":"Mining","semester":6,"url":"http://example.invalid"}]}',
      ),
      throwsFormatException,
    );
  });

  test('shared timetable excludes attendance and remains importable', () async {
    final data = await setup();
    final s = data.subjects.single;
    await repo.setBaseline(s.id, '2026-12-11', 18, 2, true, now);
    await repo.addSlot(data.term!, s.id, 5, 780, 840, 'A1', '2026-12-01');
    final json = shareTimetable(await repo.load(now));
    final parsed = TimetableImport.parse(json);
    expect(parsed.subjects.single.code, s.code);
    expect(parsed.slots.single.room, 'A1');
    expect(json, isNot(contains('priorPresent')));
    expect(json, isNot(contains('lectures')));
  });

  test('v1 database upgrades without clearing existing subject data', () async {
    await db.close();
    fixtureClosed = true;
    final directory = await Directory.systemTemp.createTemp('attendx-upgrade-');
    final file = File('${directory.path}/v1.sqlite');
    final previous = AppDatabase.forTesting(NativeDatabase(file));
    try {
      final oldRepo = AttendanceRepository(previous);
      await oldRepo.createSemester('Existing', '2026-12-01', '2026-12-31');
      final term = (await oldRepo.load(now)).term!;
      await oldRepo.saveSubject(term.id, 'KEEP', 'Keep existing', 75);
      final s = (await oldRepo.load(now)).subjects.single;
      await oldRepo.addExtra(term, s.id, '2026-12-10', 540, 600, '');
      await oldRepo.markLecture(
        (await oldRepo.load(now)).lectures.single.id,
        'present',
        now,
      );
      // V1 is identical except for the new preference table and schema version.
      await previous.customStatement('DROP TABLE subject_preferences');
      await previous.customStatement(
        'ALTER TABLE timetable_slots DROP COLUMN until_day',
      );
      await previous.customStatement(
        'ALTER TABLE subjects DROP COLUMN teaching_start',
      );
      await previous.customStatement(
        'ALTER TABLE subjects DROP COLUMN teaching_end',
      );
      await previous.customStatement('PRAGMA user_version = 1');
    } finally {
      await previous.close();
    }
    final upgraded = AppDatabase.forTesting(NativeDatabase(file));
    try {
      final next = AttendanceRepository(upgraded);
      final data = await next.load(now);
      expect(data.subjects.single.code, 'KEEP');
      expect(data.stats(data.subjects.single).present, 1);
      await next.setTarget(data.subjects.single.id, 90);
      expect((await next.load(now)).preferences.values.single.target, 90);
    } finally {
      await upgraded.close();
      await directory.delete(recursive: true);
    }
  });
}
