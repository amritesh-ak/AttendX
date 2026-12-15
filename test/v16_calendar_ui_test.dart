import 'package:attendx/core/database.dart';
import 'package:attendx/core/providers.dart';
import 'package:attendx/core/repository.dart';
import 'package:attendx/features/earlier_attendance.dart';
import 'package:attendx/features/screens.dart';
import 'package:attendx/features/weekly_timetable.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2027, 1, 20, 12);
  const term = TermRow(
    id: 1,
    title: 'QA semester',
    startDay: '2027-01-01',
    endDay: '2027-02-28',
    active: true,
  );
  const subject = SubjectRow(
    id: 1,
    semesterId: 1,
    code: 'QA1',
    name: 'Example course',
    threshold: 75,
  );
  const old = SlotRow(
    id: 1,
    subjectId: 1,
    weekday: 1,
    startMinute: 540,
    endMinute: 600,
    room: 'A',
    effectiveDay: '2027-01-01',
    untilDay: '2027-01-18',
    active: false,
  );
  const next = SlotRow(
    id: 2,
    subjectId: 1,
    weekday: 3,
    startMinute: 660,
    endMinute: 720,
    room: 'B',
    effectiveDay: '2027-01-18',
    active: true,
  );
  const cancelled = LectureRow(
    id: 1,
    subjectId: 1,
    slotId: 2,
    day: '2027-01-20',
    startMinute: 660,
    endMinute: 720,
    room: 'B',
    status: 'cancelled',
  );
  const extra = LectureRow(
    id: 2,
    subjectId: 1,
    slotId: null,
    day: '2027-01-20',
    startMinute: 780,
    endMinute: 840,
    room: 'C',
    status: 'pending',
  );
  const holiday = HolidayRow(
    id: 1,
    semesterId: 1,
    day: '2027-01-11',
    label: 'Holiday',
  );
  const pref = PreferenceRow(
    subjectId: 1,
    cutoff: '2027-01-18',
    priorPresent: 1,
    priorAbsent: 0,
    historyKnown: true,
    target: 0,
  );
  const snapshot = SemesterSnapshot(
    [term],
    term,
    [subject],
    [next],
    [cancelled, extra],
    [holiday],
    {1: pref},
    null,
    [old, next],
  );

  test(
    'earlier calendar markers use historical pattern and exclude holidays',
    () {
      expect(earlierScheduledDates(snapshot, subject, pref.cutoff), {
        '2027-01-04': 1,
      });
    },
  );
  test(
    'week view uses effective dates, actual cancellation and extra, not duplicate predictions',
    () {
      final historical = timetableForDay(snapshot, DateTime(2027, 1, 4));
      expect(historical.single.start, 540);
      expect(historical.single.status, 'earlier schedule');
      expect(timetableForDay(snapshot, DateTime(2027, 1, 11)), isEmpty);
      expect(timetableForDay(snapshot, DateTime(2027, 1, 18)), isEmpty);
      final today = timetableForDay(snapshot, now);
      expect(today.map((e) => e.status), ['cancelled', 'pending']);
      expect(today.last.extra, isTrue);
      expect(
        timetableForDay(snapshot, DateTime(2027, 1, 27)).single.start,
        660,
      );
      expect(timetableForDay(snapshot, DateTime(2027, 3, 1)), isEmpty);
    },
  );
  test(
    'unknown earlier period can reopen as pending without altering subsequent records; known totals cannot',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = AttendanceRepository(db);
      await repo.createSemester('QA', term.startDay, term.endDay);
      final t = (await repo.load(now)).term!;
      await repo.saveSubject(t.id, 'A', 'Example', 75);
      final s = (await repo.load(now)).subjects.single;
      await repo.addSlot(t, s.id, 1, 540, 600, 'A', t.startDay);
      await repo.setBaseline(s.id, '2027-01-18', 0, 0, false, now);
      final current = await repo.load(now);
      final recent = current.lectures.singleWhere((r) => r.day == '2027-01-18');
      await repo.markLecture(recent.id, 'present', now);
      await repo.reopenUnknownHistory(s.id, '2027-01-18', now);
      final reopened = await repo.load(now);
      expect(reopened.preferences[s.id]!.cutoff, isEmpty);
      expect(
        reopened.lectures
            .where((r) => r.day.compareTo('2027-01-18') < 0)
            .map((r) => r.status),
        ['pending', 'pending'],
      );
      expect(
        reopened.lectures.singleWhere((r) => r.id == recent.id).status,
        'present',
      );
      await repo.setBaseline(s.id, '2027-01-18', 1, 1, true, now);
      await expectLater(
        repo.reopenUnknownHistory(s.id, '2027-01-18', now),
        throwsFormatException,
      );
      expect((await repo.load(now)).preferences[s.id]!.priorPresent, 1);
    },
  );
  Future<void> mount(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          snapshotProvider.overrideWith((ref) async => snapshot),
          clockProvider.overrideWith((ref) => Stream.value(now)),
        ],
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('history defaults to calendar and totals editor is inline', (
    tester,
  ) async {
    await mount(tester, const SubjectHistoryScreen(id: 1));
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    // History QA: lay out and center controls before interacting.
    Finder historyScroll() => find.descendant(
      of: find.byType(ListView),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    Future<void> reveal(Finder target) async {
      expect(historyScroll(), findsOneWidget);
      if (target.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          target,
          120,
          scrollable: historyScroll(),
        );
        await tester.pumpAndSettle();
      }
      expect(target, findsOneWidget);
      await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
      await tester.pumpAndSettle();
      expect(target, findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    Future<void> tapVisible(Finder target) async {
      await reveal(target);
      expect(target.hitTestable(), findsOneWidget);
      await tester.tap(target.hitTestable());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await tapVisible(find.text('4'));
    await tapVisible(find.text('Enter earlier totals'));
    final attended = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Attended',
    );
    await reveal(attended);
    expect(find.byType(EarlierTotalsPanel), findsOneWidget);
    expect(find.text('Attended'), findsOneWidget);
    expect(tester.widget<TextField>(attended).controller?.text, '1');
    final missed = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Missed',
    );
    expect(missed, findsOneWidget);
    expect(tester.widget<TextField>(missed).controller?.text, '0');
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('day timeline switches to compact week grid on a phone width', (
    tester,
  ) async {
    await mount(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: WeeklyTimetable(data: snapshot, now: now, onEdit: (_) {}),
        ),
      ),
    );
    expect(find.text('Day'), findsOneWidget);
    expect(find.text('Example course'), findsWidgets);
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.byType(Table), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
