import 'package:attendx/features/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('failed async save retains typed input and persistent error', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                await askFields(
                  context,
                  'QA form',
                  [const FieldSpec('code', 'Code')],
                  submit: (values) async {
                    attempts++;
                    if (attempts == 1) {
                      throw const FormatException('Duplicate course code');
                    }
                  },
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'A123');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('A123'), findsOneWidget);
    expect(find.text('Duplicate course code'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Duplicate course code'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('QA form'), findsNothing);
  });
}
