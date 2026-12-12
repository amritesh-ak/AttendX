/// Strict percentage calculations. Future schedule counts are conditional, not guarantees.
class BunkBudget {
  const BunkBudget({
    required this.present,
    required this.absent,
    required this.pending,
    required this.future,
    required this.threshold,
    this.historyKnown = true,
  });
  final int present, absent, pending, future, threshold;
  final bool historyKnown;
  int get conducted => present + absent;
  int get conservativeTotal => conducted + pending;
  int get expectedTotal => conservativeTotal + future;
  double? get percentage => conducted == 0 ? null : 100 * present / conducted;
  int? get effective => !historyKnown
      ? null
      : _positive(100 * present ~/ threshold - conservativeTotal);
  int? get semester => !historyKnown
      ? null
      : _cap(
          (100 - threshold) * expectedTotal ~/ 100 - absent - pending,
          future,
        );
  double? get maximum => !historyKnown || expectedTotal == 0
      ? null
      : 100 * (present + future) / expectedTotal;
  bool? get recoveryPossible => !historyKnown || expectedTotal == 0
      ? null
      : 100 * (present + future) >= threshold * expectedTotal;
  int? get recovery {
    if (!historyKnown) {
      return null;
    }
    final deficit = threshold * conservativeTotal - 100 * present;
    if (deficit <= 0) {
      return 0;
    }
    if (threshold == 100) {
      return null;
    }
    return (deficit + 99 - threshold) ~/ (100 - threshold);
  }

  static int _positive(int n) => n < 0 ? 0 : n;
  static int _cap(int n, int max) => n < 0
      ? 0
      : n > max
      ? max
      : n;
}
