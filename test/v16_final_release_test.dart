import 'package:attendx/core/app_updates.dart';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/repository.dart';
import 'package:attendx/features/weekly_timetable.dart';
import 'package:attendx/features/catalog_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('offline catalog shows persisted saved-copy timestamp', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CampusCatalogScreen(
          download: (_) async {
            throw const FormatException('Offline QA');
          },
          readCache: (_) async => '{"version":1,"timetables":[]}',
          writeCache: (_, _) async {},
          readCacheTime: (_) async =>
              DateTime(2027, 1, 5, 10, 30).millisecondsSinceEpoch,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Offline copy · may be outdated'), findsOneWidget);
    expect(find.text('Saved copy: 2027-01-05 10:30'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('missing release is invalid, explicit null means unpublished', () {
    expect(() => AppRelease.parse('{"schema":1}'), throwsFormatException);
    expect(AppRelease.parse('{"schema":1,"release":null}'), isNull);
    final release = AppRelease.parse(
      '{"schema":1,"release":{"version":"1.6.1","build":17,"url":"https://github.com/amritesh-ak/AttendX/releases/download/v1.6.1/AttendX.apk","notes":"QA"}}',
    );
    expect(
      AppUpdateResult(
        const InstalledApp('1.6.0', 16, false),
        release,
      ).available,
      isTrue,
    );
    expect(
      AppUpdateResult(
        const InstalledApp('1.6.1', 17, false),
        release,
      ).available,
      isFalse,
    );
  });
  test(
    'extra class clash uses future patterns, cancellations, and exclusive interval boundaries',
    () {
      const term = TermRow(
        id: 1,
        title: 'QA',
        startDay: '2027-01-01',
        endDay: '2027-02-28',
        active: true,
      );
      const a = SubjectRow(
        id: 1,
        semesterId: 1,
        code: 'A',
        name: 'Course A',
        threshold: 75,
      );
      const b = SubjectRow(
        id: 2,
        semesterId: 1,
        code: 'B',
        name: 'Course B',
        threshold: 75,
      );
      const slot = SlotRow(
        id: 2,
        subjectId: 2,
        weekday: 1,
        startMinute: 540,
        endMinute: 600,
        room: 'B',
        effectiveDay: '2027-01-01',
        active: true,
      );
      const cancelled = LectureRow(
        id: 2,
        subjectId: 2,
        slotId: 2,
        day: '2027-01-11',
        startMinute: 540,
        endMinute: 600,
        room: 'B',
        status: 'cancelled',
      );
      const holiday = HolidayRow(
        id: 1,
        semesterId: 1,
        day: '2027-01-18',
        label: 'Holiday',
      );
      const snapshot = SemesterSnapshot(
        [term],
        term,
        [a, b],
        [slot],
        [cancelled],
        [holiday],
      );
      expect(
        conflictingCourses(
          snapshot,
          a.id,
          DateTime(2027, 1, 4),
          570,
          630,
        ).single.subject.code,
        'B',
      );
      expect(
        conflictingCourses(snapshot, a.id, DateTime(2027, 1, 4), 600, 660),
        isEmpty,
      );
      expect(
        conflictingCourses(snapshot, b.id, DateTime(2027, 1, 4), 570, 630),
        isEmpty,
      );
      expect(
        conflictingCourses(snapshot, a.id, DateTime(2027, 1, 11), 570, 630),
        isEmpty,
      );
      expect(
        conflictingCourses(snapshot, a.id, DateTime(2027, 1, 18), 570, 630),
        isEmpty,
      );
    },
  );
}
