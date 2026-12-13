import 'package:attendx/core/providers.dart';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/repository.dart';
import 'package:attendx/features/feedback.dart';
import 'package:attendx/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 11, 12);
  const term = TermRow(
    id: 1,
    title: 'Test semester',
    startDay: '2026-12-01',
    endDay: '2026-12-31',
    active: true,
  );
  const subject = SubjectRow(
    id: 1,
    semesterId: 1,
    code: 'TEST1',
    name: 'Test subject',
    threshold: 75,
  );
  const second = SubjectRow(
    id: 2,
    semesterId: 1,
    code: 'TEST2',
    name: 'Other subject',
    threshold: 75,
  );
  const lecture = LectureRow(
    id: 1,
    subjectId: 1,
    slotId: null,
    day: '2026-12-10',
    startMinute: 540,
    endMinute: 600,
    room: '',
    status: 'pending',
  );
  const other = LectureRow(
    id: 2,
    subjectId: 2,
    slotId: null,
    day: '2026-12-09',
    startMinute: 540,
    endMinute: 600,
    room: '',
    status: 'pending',
  );
  const today = LectureRow(
    id: 3,
    subjectId: 1,
    slotId: null,
    day: '2026-12-11',
    startMinute: 780,
    endMinute: 840,
    room: '',
    status: 'pending',
  );
  Future<void> mount(WidgetTester tester, SemesterSnapshot snapshot) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          snapshotProvider.overrideWith((ref) async => snapshot),
          clockProvider.overrideWith((ref) => Stream.value(now)),
        ],
        child: const AttendX(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }

  testWidgets('empty app starts onboarding and can open setup', (tester) async {
    await mount(tester, const SemesterSnapshot([], null, [], [], [], []));
    expect(find.text('Set up semester'), findsOneWidget);
    await tester.tap(find.text('Set up semester'));
    await tester.pumpAndSettle();
    expect(find.text('Semester & subjects'), findsOneWidget);
    expect(find.text('Create semester manually'), findsOneWidget);
    expect(find.text('Choose from campus catalog'), findsOneWidget);
    expect(find.text('Import JSON file'), findsOneWidget);
    expect(find.text('More import options'), findsNothing);
    await unmount(tester);
  });
  testWidgets(
    'past bulk confirms and review is subject scoped; no global History tab',
    (tester) async {
      await mount(
        tester,
        const SemesterSnapshot([term], term, [subject, second], [], [
          other,
          lecture,
          today,
        ], []),
      );
      expect(find.text('History'), findsNothing);
      expect(find.text('2 previous lectures pending'), findsOneWidget);
      await tester.ensureVisible(find.text('Mark previous present'));
      await tester.tap(find.text('Mark previous present'));
      await tester.pumpAndSettle();
      expect(find.text('Mark 2 previous classes present?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text('Previous attendance'), findsOneWidget);
      await tester.tap(find.text('Test subject'));
      await tester.pumpAndSettle();
      expect(find.text('TEST1 · Test subject'), findsOneWidget);
      expect(find.text('Mark 1 previous present'), findsOneWidget);
      expect(find.text('2026-12-10'), findsOneWidget);
      expect(find.text('2026-12-09'), findsNothing);
      expect(find.text('2026-12-11'), findsNothing); // unstarted class
      expect(find.text('Present'), findsOneWidget);
      expect(find.text('Absent'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    },
  );
  testWidgets('Home has subject bunk budgets and no aggregate bunk total', (
    tester,
  ) async {
    await mount(
      tester,
      const SemesterSnapshot([term], term, [subject, second], [], [], []),
    );
    expect(find.text('Safe Bunks (Overall)'), findsNothing);
    await tester.scrollUntilVisible(find.text('Test subject'), 180);
    expect(find.text('Safe bunks'), findsWidgets);
    expect(find.text('Sem. est.'), findsWidgets);
    await tester.tap(find.text('Test subject'));
    await tester.pumpAndSettle();
    expect(find.text('Safe bunks now'), findsOneWidget);
    expect(find.text('Semester estimate'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });
  testWidgets(
    'action feedback expires at three seconds even with accessible navigation; replacement wins',
    (tester) async {
      final key = GlobalKey<ScaffoldMessengerState>();
      await tester.pumpWidget(
        MaterialApp(
          scaffoldMessengerKey: key,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(accessibleNavigation: true),
            child: child!,
          ),
          home: const Scaffold(body: Text('Home')),
        ),
      );
      showAttendanceFeedback(key.currentState!, 'First', undo: () {});
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('First'), findsOneWidget);
      showAttendanceFeedback(key.currentState!, 'Second', undo: () {});
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('First'), findsNothing);
      expect(find.text('Second'), findsOneWidget);
      await tester.pump(attendanceFeedbackDuration);
      await tester.pumpAndSettle();
      expect(find.text('Second'), findsNothing);
      await unmount(tester);
    },
  );
}
