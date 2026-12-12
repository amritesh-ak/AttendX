import 'dart:io';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/import_data.dart';
import 'package:attendx/core/repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  var fixtureClosed = false;
  late AttendanceRepository repo;
  final now = DateTime(2026, 12, 11, 12); // Friday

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
    await repo.createSemester('Test semester', '2026-12-01', '2026-12-31');
    final term = (await repo.load(now)).term!;
    await repo.saveSubject(term.id, 'mn321', 'Surface Mining', 75);
    return repo.load(now);
  }

  test(
    'weekly generation is idempotent and future lectures cannot be marked',
    () async {
      final data = await setup();
      final subject = data.subjects.single;
      await repo.addSlot(
        data.term!,
        subject.id,
        5,
        540,
        600,
        'A1',
        '2026-12-01',
      );
      await repo.addSlot(
        data.term!,
        subject.id,
        5,
        780,
        840,
        'A2',
        '2026-12-01',
      );
      final first = await repo.load(now);
      expect(first.lectures.length, 4);
      expect(
        (await repo.load(now)).lectures.map((l) => l.id),
        first.lectures.map((l) => l.id),
      );
      final future = first.lectures.last;
      await expectLater(
        repo.markLecture(future.id, 'present', now),
        throwsFormatException,
      );
      await repo.markLecture(first.lectures.first.id, 'present', now);
      await repo.markLecture(first.lectures[1].id, 'absent', now);
      await repo.markLecture(future.id, 'cancelled', now);
      final stats = (await repo.load(now)).stats(subject);
      expect(stats.total, 2);
      expect(stats.percentage, 50);
      expect(stats.cancelled, 1);
      await repo.markLecture(first.lectures[1].id, 'present', now);
      expect((await repo.load(now)).stats(subject).percentage, 100);
      await repo.markLecture(first.lectures[1].id, 'pending', now);
      expect((await repo.load(now)).stats(subject).total, 1);
    },
  );

  test('bunk advice accounts for unresolved and upcoming lectures', () async {
    final data = await setup();
    final subject = data.subjects.single;
    final term = data.term!;
    expect(data.advice(subject, now), BunkAdvice.noClass);
    await repo.addExtra(term, subject.id, '2026-12-11', 780, 840, '');
    expect((await repo.load(now)).advice(subject, now), BunkAdvice.noRecords);
    for (var i = 0; i < 3; i++) {
      await repo.addExtra(
        term,
        subject.id,
        '2026-12-10',
        540 + i * 60,
        600 + i * 60,
        '',
      );
    }
    var snapshot = await repo.load(now);
    expect(snapshot.endedPending(now), hasLength(3));
    expect(snapshot.advice(subject, now), BunkAdvice.unresolved);
    for (final lecture in snapshot.endedPending(now)) {
      await repo.markLecture(lecture.id, 'present', now);
    }
    snapshot = await repo.load(now);
    expect(snapshot.endedPending(now), isEmpty);
    expect(snapshot.advice(subject, now), BunkAdvice.safe);
    expect(
      snapshot.advice(subject, DateTime(2026, 12, 11, 13)),
      BunkAdvice.noUpcoming,
    );
    expect(snapshot.endedPending(DateTime(2026, 12, 11, 13)), isEmpty);
    final end = DateTime(2026, 12, 11, 14);
    expect(snapshot.endedPending(end), hasLength(1));
    await repo.markLecture(snapshot.endedPending(end).single.id, 'absent', end);
    snapshot = await repo.load(end);
    expect(snapshot.advice(subject, end), BunkAdvice.noUpcoming);
    expect(snapshot.stats(subject).percentage, 75);
    await repo.addExtra(term, subject.id, '2026-12-11', 900, 960, '');
    expect((await repo.load(end)).advice(subject, end), BunkAdvice.attend);
  });

  test(
    'holiday removes only pending recurring records and removal regenerates',
    () async {
      final data = await setup();
      final subject = data.subjects.single;
      final term = data.term!;
      await repo.addSlot(term, subject.id, 5, 540, 600, '', '2026-12-01');
      await repo.addSlot(term, subject.id, 5, 600, 660, '', '2026-12-01');
      await repo.addExtra(term, subject.id, '2026-12-11', 660, 690, 'Extra');
      final before = await repo.load(now);
      final today = before.lectures
          .where((l) => l.day == '2026-12-11')
          .toList();
      await repo.markLecture(today.first.id, 'present', now);
      await repo.addHoliday(term, '2026-12-11', 'Holiday');
      final during = await repo.load(now);
      expect(during.lectures.where((l) => l.day == '2026-12-11').length, 2);
      expect(during.stats(subject).present, 1);
      expect(during.lectures.any((l) => l.slotId == null), isTrue);
      await repo.removeHoliday(during.holidays.single.id);
      expect(
        (await repo.load(
          now,
        )).lectures.where((l) => l.day == '2026-12-11').length,
        3,
      );
    },
  );

  test(
    'retiring a slot preserves history and removes only not-started pending rows',
    () async {
      final data = await setup();
      final subject = data.subjects.single;
      await repo.addSlot(data.term!, subject.id, 5, 780, 840, '', '2026-12-01');
      final before = await repo.load(now);
      expect(before.lectures.length, 2);
      await repo.markLecture(before.lectures.first.id, 'present', now);
      await repo.retireSlot(before.slots.single.id, now);
      final after = await repo.load(now);
      expect(after.slots, isEmpty);
      expect(after.lectures.single.status, 'present');
      expect((await repo.load(DateTime(2026, 12, 18))).lectures.length, 1);
    },
  );

  test('semester switch retains records; subject removal cascades', () async {
    final first = await setup();
    final subject = first.subjects.single;
    await repo.addExtra(first.term!, subject.id, '2026-12-10', 540, 600, '');
    final lecture = (await repo.load(now)).lectures.single;
    await repo.markLecture(lecture.id, 'present', now);
    await repo.createSemester('Next', '2027-01-01', '2027-05-01');
    expect((await repo.load(now)).subjects, isEmpty);
    await repo.activateSemester(first.term!.id);
    expect((await repo.load(now)).stats(subject).present, 1);
    await repo.deleteSubject(subject.id);
    expect(await db.select(db.lectureInstances).get(), isEmpty);
    expect((await repo.load(now)).subjects, isEmpty);
  });

  test(
    'duplicate subject and lecture rejected; invalid time/date rejected',
    () async {
      final data = await setup();
      final subject = data.subjects.single;
      await expectLater(
        repo.saveSubject(data.term!.id, 'MN321', 'Duplicate', 75),
        throwsFormatException,
      );
      await repo.addExtra(data.term!, subject.id, '2026-12-10', 540, 600, '');
      await expectLater(
        repo.addExtra(data.term!, subject.id, '2026-12-10', 540, 600, ''),
        throwsFormatException,
      );
      await expectLater(
        repo.addExtra(data.term!, subject.id, '2026-11-10', 540, 600, ''),
        throwsFormatException,
      );
      await expectLater(
        repo.addExtra(data.term!, subject.id, '2026-12-10', 600, 540, ''),
        throwsFormatException,
      );
    },
  );

  test('attendance survives closing and reopening a SQLite file', () async {
    await db.close();
    fixtureClosed = true;
    final directory = await Directory.systemTemp.createTemp('attendx-test-');
    final file = File('${directory.path}/attendance.sqlite');
    try {
      final firstDb = AppDatabase.forTesting(NativeDatabase(file));
      try {
        final firstRepo = AttendanceRepository(firstDb);
        await firstRepo.createSemester(
          'Persistent',
          '2026-12-01',
          '2026-12-31',
        );
        final term = (await firstRepo.load(now)).term!;
        await firstRepo.saveSubject(term.id, 'P1', 'Persistent subject', 75);
        final subject = (await firstRepo.load(now)).subjects.single;
        await firstRepo.addExtra(term, subject.id, '2026-12-10', 540, 600, '');
        final lecture = (await firstRepo.load(now)).lectures.single;
        await firstRepo.markLecture(lecture.id, 'present', now);
      } finally {
        await firstDb.close();
      }
      final secondDb = AppDatabase.forTesting(NativeDatabase(file));
      try {
        final reopened = await AttendanceRepository(secondDb).load(now);
        expect(reopened.stats(reopened.subjects.single).present, 1);
        expect(reopened.lectures.single.status, 'present');
      } finally {
        await secondDb.close();
      }
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test(
    'validated import creates all rows atomically and generates occurrences',
    () async {
      final input = TimetableImport.parse(
        '''{"version":1,"semester":"Example","start":"2026-12-01","end":"2026-12-31","subjects":[{"code":"EX1","name":"Example"}],"slots":[{"code":"EX1","weekday":5,"start":"09:00","end":"10:00"}],"holidays":[{"date":"2026-12-04","label":"Holiday"}]}''',
      );
      await repo.importTimetable(input);
      final result = await repo.load(now);
      expect(result.subjects.single.threshold, 75);
      expect(result.lectures.single.day, '2026-12-11');
      expect(result.lectures.single.status, 'pending');
      expect(result.stats(result.subjects.single).total, 0);
    },
  );
}
