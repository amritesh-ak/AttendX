import 'package:attendx/core/catalog.dart';
import 'package:attendx/core/platform.dart';
import 'package:attendx/core/providers.dart';
import 'package:attendx/core/repository.dart';
import 'package:attendx/features/catalog_reminder.dart';
import 'package:attendx/features/screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _catalog = '''
{"version":1,"timetables":[{"branch":"Demo","semester":6,
"url":"https://example.invalid/demo.json"}]}
''';
const _input = '''
{"version":1,"semester":"Demo VI","start":"2027-01-01","end":"2027-04-30",
"subjects":[{"code":"CORE","name":"Core course"},
{"code":"DE1","name":"First elective"},{"code":"DE2","name":"Second elective"}],
"slots":[
{"code":"CORE","weekday":1,"start":"08:00","end":"08:55"},
{"code":"DE1","weekday":2,"start":"10:00","end":"10:55"},
{"code":"DE2","weekday":3,"start":"10:00","end":"10:55"},
{"code":"DE2","weekday":5,"start":"10:00","end":"10:55"}],
"holidays":[{"date":"2027-01-26","label":"Republic Day"}]}
''';

Future<void> _setup(WidgetTester tester, {String? cached = _input}) async {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(AttendXPlatform.channel, (call) async {
    if (call.method == 'openFile') return _input;
    if (call.method == 'readCatalogCache') {
      return call.arguments == campusCatalogUrl ? _catalog : cached;
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(AttendXPlatform.channel, null),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        snapshotProvider.overrideWith(
          (ref) async => const SemesterSnapshot([], null, [], [], [], []),
        ),
      ],
      child: const MaterialApp(home: SetupScreen()),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byType(CatalogReminder), findsNothing);
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = text.startsWith("Select ")
      ? find.widgetWithText(InputDecorator, text).last
      : find.text(text).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

// Flutter widget tests block real HTTP. Exercise the actual validated cache path.
Future<void> _fetch(WidgetTester tester) async {
  for (final label in [
    'Choose from campus catalog',
    'Select department',
    'Demo',
    'Select academic year',
    'Year 3',
    'Review timetable',
  ]) {
    await _tap(tester, label);
  }
  expect(find.byType(CatalogReminder), findsNothing);
}

Future<void> _confirmed(WidgetTester tester) async {
  await _setup(tester);
  await _fetch(tester);
  await _tap(tester, 'Review saved timetable');
  expect(find.byType(CatalogReminder), findsOneWidget);
  expect(find.text('Create semester'), findsNothing);
}

void main() {
  testWidgets(
    'Choose courses removes only unchecked courses and all their slots',
    (tester) async {
      await _confirmed(tester);
      await _tap(tester, 'Choose courses');
      await _tap(tester, 'DE2');
      await _tap(tester, 'Review selected');
      expect(find.byType(CatalogReminder), findsNothing);
      expect(
        find.text('2 subjects · 2 weekly classes · 1 holidays'),
        findsOneWidget,
      );
      expect(find.textContaining('CORE ·'), findsOneWidget);
      expect(find.textContaining('DE1 ·'), findsOneWidget);
      expect(find.textContaining('DE2'), findsNothing);
      expect(find.text('Create semester'), findsOneWidget);
      await _tap(tester, 'Cancel');
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'Review all preserves the full preview and allows course selection',
    (tester) async {
      await _confirmed(tester);
      await _tap(tester, 'Review all');
      expect(
        find.text('3 subjects · 4 weekly classes · 1 holidays'),
        findsOneWidget,
      );
      expect(find.text('Create semester'), findsOneWidget);
      await _tap(tester, 'Choose courses');
      expect(find.text('Select your courses'), findsOneWidget);
      await _tap(tester, 'Cancel');
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets('Back dismisses the reminder without importing', (tester) async {
    await _confirmed(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Choose from campus catalog'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Failed fetch and back never show a reminder', (tester) async {
    await _setup(tester, cached: 'invalid data');
    await _fetch(tester);
    expect(
      find.textContaining('Could not open this timetable'),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Choose from campus catalog'), findsOneWidget);
  });

  testWidgets('A JSON file still opens the original review directly', (
    tester,
  ) async {
    await _setup(tester);
    await _tap(tester, 'Import JSON file');
    expect(find.byType(CatalogReminder), findsNothing);
    expect(find.text('Review timetable'), findsOneWidget);
    expect(
      find.text('3 subjects · 4 weekly classes · 1 holidays'),
      findsOneWidget,
    );
  });

  testWidgets('Reminder scrolls on a small dark screen with larger text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: const MediaQuery(
          data: MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.5),
          ),
          child: Scaffold(body: CatalogReminder()),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Uncheck any DEs'), findsOneWidget);
    expect(find.textContaining('Add weekly class'), findsOneWidget);
    await tester.ensureVisible(find.text('Labs and other classes'));
    await tester.pumpAndSettle();
    expect(find.text('Choose courses').hitTestable(), findsOneWidget);
    expect(find.text('Review all').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
