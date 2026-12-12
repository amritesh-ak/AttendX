import 'package:attendx/core/bunk_budget.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('natural semester projection drops when five classes are cancelled', () {
    const before = BunkBudget(
      present: 16,
      absent: 4,
      pending: 0,
      future: 10,
      threshold: 75,
    );
    const after = BunkBudget(
      present: 16,
      absent: 4,
      pending: 0,
      future: 5,
      threshold: 75,
    );
    expect(before.effective, 1);
    expect(after.effective, 1);
    expect(before.semester, 3);
    expect(after.semester, 2);
    expect(after.percentage, 80);
  });
  test(
    'unresolved classes are possible absences for safety, not recorded attendance',
    () {
      const b = BunkBudget(
        present: 18,
        absent: 4,
        pending: 2,
        future: 6,
        threshold: 75,
      );
      expect(b.percentage, closeTo(81.81818, .0001));
      expect(b.effective, 0);
      expect(b.semester, 1);
    },
  );
  test('impossible recovery and no records', () {
    const b = BunkBudget(
      present: 13,
      absent: 7,
      pending: 0,
      future: 5,
      threshold: 75,
    );
    expect(b.recoveryPossible, false);
    expect(b.maximum, 72);
    expect(b.semester, 0);
    const empty = BunkBudget(
      present: 0,
      absent: 0,
      pending: 0,
      future: 30,
      threshold: 75,
    );
    expect(empty.percentage, isNull);
    expect(empty.effective, 0);
    expect(empty.semester, 7);
    const unknown = BunkBudget(
      present: 10,
      absent: 0,
      pending: 0,
      future: 10,
      threshold: 75,
      historyKnown: false,
    );
    expect(unknown.effective, isNull);
    expect(unknown.semester, isNull);
  });
  test('budget equals exhaustive exact integer comparisons', () {
    for (final r in [1, 50, 75, 80, 99, 100]) {
      for (var p = 0; p <= 12; p++) {
        for (var a = 0; a <= 8; a++) {
          for (var u = 0; u <= 4; u++) {
            for (var f = 0; f <= 10; f++) {
              final b = BunkBudget(
                present: p,
                absent: a,
                pending: u,
                future: f,
                threshold: r,
              );
              var expected = 0;
              for (var skip = 0; skip <= f; skip++) {
                if (100 * (p + f - skip) >= r * (p + a + u + f)) {
                  expected = skip;
                }
              }
              expect(b.semester, expected);
              final earned = b.effective!;
              if (earned > 0) {
                expect(100 * p, greaterThanOrEqualTo(r * (p + a + u + earned)));
              }
              expect(100 * p, lessThan(r * (p + a + u + earned + 1)));
            }
          }
        }
      }
    }
  });
}
