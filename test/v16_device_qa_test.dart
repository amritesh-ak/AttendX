import 'dart:io';
import 'package:attendx/core/calendar.dart';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/providers.dart';
import 'package:attendx/core/repository.dart';
import 'package:attendx/features/screens.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('schema 2 migration keeps past attendance and resets future present', () async {
    final now = DateTime.now();
    final past = dayKey(DateTime(now.year, now.month, now.day - 2));
    final future = dayKey(DateTime(now.year, now.month, now.day + 2));
    final dir = await Directory.systemTemp.createTemp('attendx-qa-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/schema2.sqlite');
    final old = AppDatabase.forTesting(NativeDatabase(file));
    try {
      final repo = AttendanceRepository(old);
      await repo.createSemester('QA migration', past, future);
      final term = (await repo.load(now)).term!;
      await repo.saveSubject(term.id, 'QA1', 'QA subject', 75);
      final subject = (await repo.load(now)).subjects.single;
      await repo.addExtra(term, subject.id, past, 540, 600, '');
      await repo.addExtra(term, subject.id, future, 540, 600, '');
      // Recreate the legacy advance-present state deliberately.
      await old.customStatement("UPDATE lecture_instances SET status = 'present'");
      await old.customStatement('ALTER TABLE timetable_slots DROP COLUMN until_day');
      await old.customStatement('ALTER TABLE subjects DROP COLUMN teaching_start');
      await old.customStatement('ALTER TABLE subjects DROP COLUMN teaching_end');
      await old.customStatement('PRAGMA user_version = 2');
    } finally {
      await old.close();
    }
    final upgraded = AppDatabase.forTesting(NativeDatabase(file));
    try {
      final repo = AttendanceRepository(upgraded);
      final snapshot = await repo.load(now);
      expect(snapshot.subjects.single.code, 'QA1');
      final rows = await upgraded.select(upgraded.lectureInstances).get();
      expect(rows.singleWhere((r) => r.day == past).status, 'present');
      expect(rows.singleWhere((r) => r.day == future).status, 'pending');
      expect((await upgraded.customSelect('PRAGMA user_version').getSingle()).read<int>('user_version'), 3);
      expect(await upgraded.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    } finally {
      await upgraded.close();
    }
  });

  final now = DateTime(2026, 12, 11, 12);
  const term = TermRow(id: 1, title: 'QA semester', startDay: '2026-12-01', endDay: '2026-12-31', active: true);
  const subject = SubjectRow(id: 1, semesterId: 1, code: 'QA1', name: 'QA subject', threshold: 75);
  const first = LectureRow(id: 1, subjectId: 1, slotId: null, day: '2026-12-09', startMinute: 540, endMinute: 600, room: '', status: 'present');
  const second = LectureRow(id: 2, subjectId: 1, slotId: null, day: '2026-12-10', startMinute: 540, endMinute: 600, room: '', status: 'absent');
  Future<void> mount(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(480, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides: [
      snapshotProvider.overrideWith((ref) async => const SemesterSnapshot([term], term, [subject], [], [first, second], [])),
      clockProvider.overrideWith((ref) => Stream.value(now)),
    ], child: MaterialApp(home: screen)));
    await tester.pumpAndSettle();
  }

  testWidgets('calendar selection cannot carry hidden lecture IDs across days', (tester) async {
    await mount(tester, const SubjectHistoryScreen(id: 1));
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('9'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Select visible'));
    await tester.tap(find.text('Select visible'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Edit 1 selected')).onPressed, isNotNull);
    await tester.ensureVisible(find.text('10'));
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Edit 0 selected')).onPressed, isNull);
    await tester.ensureVisible(find.text('9'));
    await tester.tap(find.text('9'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Edit 0 selected')).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('earlier totals entry is reachable without existing baseline', (tester) async {
    await mount(tester, const SubjectScreen(id: 1));
    final entry = find.text('Enter or correct earlier attendance');
    await tester.scrollUntilVisible(entry, 150);
    expect(entry, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
