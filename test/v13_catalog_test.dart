import 'package:attendx/core/catalog.dart';
import 'package:attendx/core/import_data.dart';
import 'package:attendx/features/catalog_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _catalog =
    '{"version":1,"timetables":[{"branch":"Mining Engineering (TEST ONLY)","semester":6,"url":"https://example.invalid/demo.json"}]}';
const _empty = '{"version":1,"timetables":[]}';
const _timetable =
    '{"version":1,"semester":"TEST ONLY","start":"2026-12-01","end":"2027-01-31","subjects":[{"code":"DEMO1","name":"Demo"}],"slots":[]}';

void main() {
  test('catalog default points to public timetable branch', () {
    expect(
      campusCatalogUrl,
      'https://raw.githubusercontent.com/amritesh-ak/AttendX/timetable/catalog.json',
    );
  });
  test('catalog supports BOM, empty publication and academic year', () {
    final entry = parseCatalog('\uFEFF$_catalog').single;
    expect(entry.academicYear, 3);
    expect(parseCatalog(_empty), isEmpty);
    expect(
      TimetableImport.parse(stripJsonBom('\uFEFF$_timetable')).title,
      'TEST ONLY',
    );
  });
  test('duplicate normalized catalog identity is rejected', () {
    expect(
      () => parseCatalog(
        '{"version":1,"timetables":[{"branch":"Mining","semester":6,"url":"https://example.invalid/a"},{"branch":" Mining ","semester":6,"url":"https://example.invalid/b"}]}',
      ),
      throwsFormatException,
    );
  });
  testWidgets('network failure can retry and empty publication is explicit', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: CampusCatalogScreen(
          download: (_) async {
            if (++attempts == 1) {
              throw StateError('offline');
            }
            return _empty;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(
      find.text('No campus timetables have been published yet.'),
      findsOneWidget,
    );
    expect(find.text('Back to manual setup'), findsOneWidget);
  });
  testWidgets(
    'department/year selection fetches timetable and returns it for review',
    (tester) async {
      TimetableImport? result;
      final requests = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<TimetableImport>(
                    MaterialPageRoute(
                      builder: (_) => CampusCatalogScreen(
                        download: (url) async {
                          requests.add(url);
                          return url == campusCatalogUrl
                              ? _catalog
                              : _timetable;
                        },
                      ),
                    ),
                  );
                },
                child: const Text('Open catalog'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open catalog'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select department'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mining Engineering (TEST ONLY)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select academic year'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Year 3').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Test data only — not an official IIT (BHU) timetable.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Review timetable'));
      await tester.tap(find.text('Review timetable'));
      await tester.pumpAndSettle();
      expect(requests, [campusCatalogUrl, 'https://example.invalid/demo.json']);
      expect(result?.title, 'TEST ONLY');
    },
  );
}
