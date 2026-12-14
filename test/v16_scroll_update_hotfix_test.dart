import 'dart:async';
import 'dart:io';

import 'package:attendx/core/app_updates.dart';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/download.dart';
import 'package:attendx/core/providers.dart';
import 'package:attendx/core/repository.dart';
import 'package:attendx/features/screens.dart';
import 'package:attendx/features/weekly_timetable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unpublished release channel differs from an unavailable server', () {
    const installed = InstalledApp('1.6.0', 16, true);
    final release = AppRelease.parse('{"schema":1,"release":null}');
    expect(AppUpdateResult(installed, release).available, isFalse);
    expect(
      appUpdateErrorMessage(DownloadHttpException(404)),
      contains('not been published'),
    );
    expect(appUpdateErrorMessage(DownloadHttpException(503)), contains('503'));
    expect(
      appUpdateErrorMessage(TimeoutException('slow')),
      contains('timed out'),
    );
    expect(
      appUpdateErrorMessage(const SocketException('offline')),
      contains('connection'),
    );
    expect(
      appUpdateErrorMessage(const FormatException('bad JSON')),
      contains('invalid data'),
    );
  });

  testWidgets('full timetable preserves independent scroll and expansion state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime(2027, 1, 20, 12);
    const term = TermRow(
      id: 931,
      title: 'Scroll QA',
      startDay: '2027-01-01',
      endDay: '2027-02-28',
      active: true,
    );
    const subject = SubjectRow(
      id: 931,
      semesterId: 931,
      code: 'QA1',
      name: 'Example course',
      threshold: 75,
    );
    const old = SlotRow(
      id: 931,
      subjectId: 931,
      weekday: 1,
      startMinute: 540,
      endMinute: 600,
      room: 'A',
      effectiveDay: '2027-01-01',
      untilDay: '2027-01-18',
      active: false,
    );
    const next = SlotRow(
      id: 932,
      subjectId: 931,
      weekday: 3,
      startMinute: 660,
      endMinute: 720,
      room: 'B',
      effectiveDay: '2027-01-18',
      active: true,
    );
    const lecture = LectureRow(
      id: 931,
      subjectId: 931,
      slotId: 932,
      day: '2027-01-20',
      startMinute: 660,
      endMinute: 720,
      room: 'B',
      status: 'pending',
    );
    const holiday = HolidayRow(
      id: 931,
      semesterId: 931,
      day: '2027-01-11',
      label: 'QA holiday',
    );
    const snapshot = SemesterSnapshot(
      [term],
      term,
      [subject],
      [next],
      [lecture],
      [holiday],
      {},
      null,
      [old, next],
    );
    Future<void> mount() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            snapshotProvider.overrideWith((ref) async => snapshot),
            clockProvider.overrideWith((ref) => Stream.value(now)),
          ],
          // Subscribe before mounting the timetable. Otherwise its initial
          // selected week can be calculated from the real machine clock while
          // the overridden StreamProvider is still loading.
          child: Consumer(
            builder: (context, ref, child) => ref.watch(clockProvider).when(
              data: (_) => const MaterialApp(home: TimetableScreen()),
              loading: () => const SizedBox.shrink(),
              error: (error, stack) => throw StateError('Fixture clock: $error'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // Scope the vertical scroll finder to the actual timetable ListView.
    final list = find.byKey(
      const PageStorageKey<String>('timetable-scroll-v2-931-null'),
    );
    final schedule = find.byKey(const ValueKey<String>('week-931-null'));
    Finder vertical() => find.descendant(
      of: list,
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    Finder control(String label) =>
        find.descendant(of: schedule, matching: find.text(label));
    Future<void> top() async {
      expect(vertical(), findsOneWidget);
      tester.state<ScrollableState>(vertical()).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Future<void> reveal(Finder target, {bool mustBeHittable = true}) async {
      // Walk the actual vertical viewport, not a nested horizontal table.
      // A missing widget must fail with its finder rather than a bare StateError.
      await top();
      for (var step = 0; target.evaluate().isEmpty && step < 100; step++) {
        final position = tester.state<ScrollableState>(vertical()).position;
        final next = (position.pixels + 120.0)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble();
        if (next == position.pixels) break;
        position.jumpTo(next);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(target, findsOneWidget,
          reason: 'Timetable target missing after scanning the viewport: $target');
      await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
      await tester.pumpAndSettle();
      if (mustBeHittable) expect(target.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    Future<void> tapVisible(Finder target) async {
      await reveal(target);
      await tester.tap(target.hitTestable());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Finder section(String title) => find.widgetWithText(ExpansionTile, title);
    Future<void> toggleSection(String title) async {
      final header = find.descendant(
        of: section(title),
        matching: find.text(title),
      );
      await tapVisible(header);
    }

    Finder sectionText(String title, String label) =>
        find.descendant(of: section(title), matching: find.text(label));
    await mount();
    await top();
    expect(tester.takeException(), isNull);
    expect(schedule, findsOneWidget);
    expect(tester.widget<WeeklyTimetable>(schedule).now, now,
        reason: 'The test must use the injected January 20 clock.');
    // Make the selected week explicit, even if a prior layout used another date.
    await tapVisible(control('Today'));
    await top();
    final thursday = find.descendant(
      of: schedule,
      matching: find.widgetWithText(InkWell, '21'),
    );
    expect(thursday, findsOneWidget,
        reason: 'January 21 must be in the week containing January 20.');
    await tapVisible(thursday);
    expect(find.text('No classes scheduled'), findsOneWidget);
    final local = MaterialLocalizations.of(tester.element(schedule));
    final emptyDay = find.text(
      '${local.formatFullDate(DateTime(2027, 1, 21))} · 0 classes',
    );
    expect(emptyDay, findsOneWidget);
    await toggleSection('Manage weekly patterns');
    await toggleSection('Earlier timetable patterns');
    await toggleSection('Upcoming extra classes');
    await toggleSection('Holidays & special days');
    expect(
      sectionText('Holidays & special days', 'QA holiday'),
      findsOneWidget,
    );
    await top();
    // The selected date must survive recycling of the schedule widget.
    expect(emptyDay, findsOneWidget);
    expect(find.text('No classes scheduled'), findsOneWidget);
    await tapVisible(control('Week'));
    expect(find.byType(Table), findsOneWidget);
    final grid = find.byKey(
      const PageStorageKey<String>('timetable-week-grid-931-null'),
    );
    await reveal(grid, mustBeHittable: false);
    final horizontal = find.descendant(
      of: grid,
      matching: find.byWidgetPredicate(
        (w) =>
            w is Scrollable &&
            (w.axisDirection == AxisDirection.right ||
                w.axisDirection == AxisDirection.left),
      ),
    );
    expect(horizontal, findsOneWidget);
    tester.state<ScrollableState>(horizontal).position.jumpTo(100);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await toggleSection('Manage weekly patterns');
    await top();
    expect(find.byType(Table), findsOneWidget);
    // The horizontal position must not be overwritten by vertical scrolling.
    await reveal(grid, mustBeHittable: false);
    expect(
      tester.state<ScrollableState>(horizontal).position.pixels,
      closeTo(100, 0.01),
    );
    await tapVisible(control('Day'));
    expect(emptyDay, findsOneWidget);
    expect(find.text('No classes scheduled'), findsOneWidget);
    await tapVisible(control('Today'));
    expect(find.text('No classes scheduled'), findsNothing);
    expect(
      find.descendant(of: schedule, matching: find.text('Example course')),
      findsOneWidget,
    );
    // Rebuild the screen with the existing global PageStorage bucket.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
    await mount();
    final holidayHeader = find.descendant(
      of: section('Holidays & special days'),
      matching: find.text('Holidays & special days'),
    );
    await reveal(holidayHeader);
    expect(
      sectionText('Holidays & special days', 'QA holiday'),
      findsOneWidget,
    );
    await toggleSection('Holidays & special days');
    await toggleSection('Holidays & special days');
    expect(
      sectionText('Holidays & special days', 'QA holiday'),
      findsOneWidget,
    );
    await top();
    expect(tester.takeException(), isNull);
  });
}
