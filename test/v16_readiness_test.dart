import 'dart:convert';
import 'package:attendx/core/app_updates.dart';
import 'package:attendx/core/backup.dart';
import 'package:attendx/core/calendar.dart';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/download.dart';
import 'package:attendx/core/import_data.dart';
import 'package:attendx/core/planning.dart';
import 'package:attendx/core/repository.dart';
import 'package:attendx/core/tabular_import.dart';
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
  tearDown(() => db.close());
  Future<SemesterSnapshot> setup() async {
    await repo.createSemester('QA', '2027-01-01', '2027-02-28');
    final term = (await repo.load(now)).term!;
    await repo.saveSubject(term.id, 'A', 'Example', 75);
    final subject = (await repo.load(now)).subjects.single;
    await repo.addSlot(term, subject.id, 2, 540, 600, 'A', term.startDay);
    return repo.load(now);
  }

  test(
    'holiday removal regenerates retired pattern before a future revision',
    () async {
      final d = await setup();
      await repo.editSlot(
        d.term!,
        d.slots.single,
        4,
        660,
        720,
        'B',
        now,
        effectiveDay: '2027-01-19',
      );
      final later = DateTime(2027, 1, 13, 8);
      final before = await repo.load(later);
      final old = before.lectures.singleWhere((l) => l.day == '2027-01-12');
      await repo.addHoliday(before.term!, old.day, 'QA holiday', now: later);
      final during = await repo.load(later);
      expect(during.lectures.where((l) => l.day == old.day), isEmpty);
      await repo.removeHoliday(during.holidays.single.id);
      final after = await repo.load(later);
      expect(
        after.lectures.singleWhere((l) => l.day == old.day).startMinute,
        540,
      );
      expect(
        after.budget(after.subjects.single, later).future,
        before.budget(before.subjects.single, later).future,
      );
    },
  );
  test(
    'multiple revisions forecast precisely and survive backup roundtrip',
    () async {
      final d = await setup();
      await repo.editSlot(
        d.term!,
        d.slots.single,
        4,
        660,
        720,
        'B',
        now,
        effectiveDay: '2027-01-19',
      );
      final mid = await repo.load(now);
      await repo.editSlot(
        mid.term!,
        mid.slots.single,
        5,
        780,
        840,
        'C',
        now,
        effectiveDay: '2027-02-02',
      );
      final revised = await repo.load(now);
      final forecast = futureClasses(revised, now, '2027-02-28');
      expect(forecast.map((l) => l.day), [
        '2027-01-05',
        '2027-01-12',
        '2027-01-21',
        '2027-01-28',
        '2027-02-05',
        '2027-02-12',
        '2027-02-19',
        '2027-02-26',
      ]);
      expect(
        revised.budget(revised.subjects.single, now).future,
        forecast.length,
      );
      await BackupData.parse(
        '\uFEFF${await BackupData.export(db)}',
      ).restore(db);
      expect(
        futureClasses(
          await repo.load(now),
          now,
          '2027-02-28',
        ).map((l) => l.key),
        forecast.map((l) => l.key),
      );
    },
  );
  test('retired future pattern cannot block semester shortening', () async {
    final d = await setup();
    await repo.addSlot(
      d.term!,
      d.subjects.single.id,
      4,
      660,
      720,
      'B',
      '2027-02-01',
    );
    final later = await repo.load(now);
    await repo.retireSlot(
      later.slots.singleWhere((s) => s.weekday == 4).id,
      now,
    );
    await repo.changeSemesterEnd(d.term!, '2027-01-31', now);
    final after = await repo.load(now);
    expect(after.term!.endDay, '2027-01-31');
    expect(after.patterns, hasLength(1));
    BackupData.parse(await BackupData.export(db));
  });
  test('semester deletion only affects archived target and cascades', () async {
    final d = await setup();
    await expectLater(repo.deleteSemester(d.term!.id), throwsFormatException);
    await repo.createSemester('Keep', '2027-03-01', '2027-03-31');
    await repo.deleteSemester(d.term!.id);
    final after = await repo.load(now);
    expect(after.terms.single.title, 'Keep');
    expect(await db.select(db.subjects).get(), isEmpty);
    expect(await db.select(db.lectureInstances).get(), isEmpty);
    expect(await db.select(db.timetableSlots).get(), isEmpty);
  });
  test(
    'near duplicate and overlapping weekly or extra classes rejected; adjacent accepted',
    () async {
      final d = await setup();
      final s = d.subjects.single;
      await expectLater(
        repo.addExtra(d.term!, s.id, '2027-01-12', 540, 601, ''),
        throwsFormatException,
      );
      await repo.addExtra(d.term!, s.id, '2027-01-06', 540, 600, '');
      await expectLater(
        repo.addExtra(d.term!, s.id, '2027-01-06', 550, 610, ''),
        throwsFormatException,
      );
      await repo.addExtra(d.term!, s.id, '2027-01-06', 600, 660, '');
      await expectLater(
        repo.addSlot(d.term!, s.id, 2, 550, 610, '', d.term!.startDay),
        throwsFormatException,
      );
    },
  );
  test(
    'subject teaching dates bound materialization and future count',
    () async {
      await repo.createSemester('QA', '2027-01-01', '2027-02-28');
      final t = (await repo.load(now)).term!;
      await repo.saveSubject(
        t.id,
        'A',
        'A',
        75,
        teachingStart: '2027-01-19',
        teachingEnd: '2027-02-02',
      );
      final s = (await repo.load(now)).subjects.single;
      await repo.addSlot(t, s.id, 2, 540, 600, '', t.startDay);
      final data = await repo.load(now);
      expect(data.budget(s, now).future, 3);
      expect(
        (await repo.load(DateTime(2027, 2, 10))).lectures.map((l) => l.day),
        ['2027-01-19', '2027-01-26', '2027-02-02'],
      );
    },
  );
  test('version 2 backup without new columns remains importable', () async {
    await setup();
    final raw = jsonDecode(await BackupData.export(db)) as Map<String, dynamic>;
    raw['version'] = 2;
    for (final row in raw['subjects'] as List) {
      final fields = row as Map;
      fields.remove('teachingStart');
      fields.remove('teachingEnd');
    }
    for (final row in raw['slots'] as List) {
      (row as Map).remove('untilDay');
    }
    final restored = BackupData.parse(jsonEncode(raw));
    expect(restored.slots.single.untilDay, isNull);
    await restored.restore(db);
    expect((await repo.load(now)).subjects.single.code, 'A');
  });
  test(
    'midsemester import retains unknown history until explicit totals',
    () async {
      final t = DateTime.now();
      final start = dayKey(DateTime(t.year, t.month, t.day - 21));
      final end = dayKey(DateTime(t.year, t.month, t.day + 30));
      final input = TimetableImport(
        'QA',
        start,
        end,
        [const ImportSubject('A', 'A', 75)],
        [const ImportSlot('A', 2, 540, 600, '')],
        [],
      );
      await repo.importTimetable(input, trackingStart: dayKey(t));
      final data = await repo.load(t);
      final s = data.subjects.single;
      expect(data.historyKnown(s.id), isFalse);
      expect(data.previousPending(t), isEmpty);
      expect(data.budget(s, t).effective, isNull);
      await repo.setBaseline(s.id, dayKey(t), 16, 4, true, t);
      expect((await repo.load(t)).historyKnown(s.id), isTrue);
    },
  );
  test(
    'BOM, short hours, weekday aliases, percentages and trailing tabs normalize',
    () {
      final data = parseTabularTimetable(
        title: 'QA',
        start: '2027-01-01',
        end: '2027-01-31',
        subjects: 'A\tA\t75%\t\t',
        slots: 'A\tTues\t9:00\t10:00\tR\t\nA|Thurs|9:00|10:00',
      );
      expect(data.subjects.single.threshold, 75);
      expect(data.slots.map((s) => s.weekday), [2, 4]);
      expect(data.slots.first.start, 540);
      final raw =
          '\uFEFF{"version":1,"semester":"QA","start":"2027-01-01","end":"2027-01-31","subjects":[{"code":"A","name":"A","threshold":"75%"}],"slots":[]}';
      expect(TimetableImport.parse(raw).subjects.single.threshold, 75);
      expect(
        () => TimetableImport.parse(raw.replaceFirst('75%', '101%')),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('threshold'),
          ),
        ),
      );
    },
  );
  test(
    'cancelled downloads and invalid URLs fail without opening connections',
    () async {
      final cancel = DownloadCancellation()..cancel();
      await expectLater(
        downloadJson('https://example.invalid', cancellation: cancel),
        throwsA(isA<DownloadCancelled>()),
      );
      await expectLater(
        downloadJson('http://example.invalid'),
        throwsFormatException,
      );
    },
  );
  test(
    'update manifests allow unpublished and official APK only, compare build codes',
    () {
      expect(AppRelease.parse('{"schema":1,"release":null}'), isNull);
      const good =
          '{"schema":1,"release":{"version":"1.7.0","build":17,"url":"https://github.com/amritesh-ak/AttendX/releases/download/v1.7.0/AttendX.apk","notes":"Fixes"}}';
      for (final bad in [
        'v1.6.4/AttendX.apk',
        'v1.7.0/Other.apk',
        'v1.7.0/AttendX.apk?foo=1',
      ]) {
        expect(
          () => AppRelease.parse(good.replaceFirst('v1.7.0/AttendX.apk', bad)),
          throwsFormatException,
        );
      }
      final r = AppRelease.parse(good)!;
      expect(
        AppUpdateResult(const InstalledApp('1.6.0', 16, false), r).available,
        isTrue,
      );
      expect(
        AppUpdateResult(const InstalledApp('1.7.0', 17, false), r).available,
        isFalse,
      );
      expect(
        () => AppRelease.parse(
          good.replaceFirst('github.com', 'example.invalid'),
        ),
        throwsFormatException,
      );
    },
  );
}
