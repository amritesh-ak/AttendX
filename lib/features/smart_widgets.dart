import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/bunk_budget.dart';
import '../core/calendar.dart';
import '../core/database.dart';
import '../core/providers.dart';
import '../core/repository.dart';
import '../core/smart_advice.dart';
import 'feedback.dart';
import 'forms.dart';

final smartPageBucket = PageStorageBucket();

Future<void> explainBudget(
  BuildContext context,
  BunkBudget budget,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Your bunk budget',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(
            '${budget.present} present · ${budget.absent} absent · ${budget.pending} unresolved',
          ),
          Text('Required: ${budget.threshold}%'),
          const SizedBox(height: 12),
          if (!budget.historyKnown)
            const Text('Earlier attendance is unknown. Resolve it first.')
          else ...[
            Text('Safe now: ${budget.effective}'),
            if (budget.conservativeTotal > 0 || (budget.effective ?? 0) > 0)
              Text(
                'After ${budget.effective} additional misses: ${precisePercentage(100 * budget.present / (budget.conservativeTotal + budget.effective!), budget.threshold)} (worst case)',
              ),
            Text(
              'After ${budget.effective! + 1} additional misses: ${precisePercentage(100 * budget.present / (budget.conservativeTotal + budget.effective! + 1), budget.threshold)}',
            ),
            const SizedBox(height: 12),
            Text('Semester estimate: ${budget.semester}'),
            Text(
              '${budget.future} future scheduled lectures; this assumes they take place. Pending records are treated as possible absences for both budgets.',
            ),
          ],
        ],
      ),
    ),
  ),
);

Future<void> correctRows(
  BuildContext context,
  WidgetRef ref,
  List<LectureRow> rows,
) async {
  if (rows.isEmpty) {
    return;
  }
  final now = DateTime.now();
  final started = rows.every((r) => hasStarted(r.day, r.startMinute, now));
  final status = await showDialog<String>(
    context: context,
    builder: (dialog) => SimpleDialog(
      title: Text('Edit ${rows.length} selected classes'),
      children: [
        if (started) ...[
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, 'present'),
            child: const Text('Present'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, 'absent'),
            child: const Text('Absent'),
          ),
        ],
        SimpleDialogOption(
          onPressed: () => Navigator.pop(dialog, 'cancelled'),
          child: const Text('Cancelled'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(dialog, 'pending'),
          child: const Text('Reset to unmarked'),
        ),
      ],
    ),
  );
  if (status == null || !context.mounted) {
    return;
  }
  if (!await confirm(
        context,
        'Change ${rows.length} classes?',
        'Selected records will be set to $status, including any already marked attendance. You can undo the last change.',
        action: 'Confirm',
      ) ||
      !context.mounted) {
    return;
  }
  await applyCorrection(context, ref, rows, status);
}

Future<void> applyCorrection(
  BuildContext context,
  WidgetRef ref,
  List<LectureRow> rows,
  String status,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  Object? token;
  final ok = await mutate(context, ref, (repo) async {
    token = await repo.correctSelected(
      {for (final r in rows) r.id: r.status},
      status,
      DateTime.now(),
    );
  });
  if (ok && messenger.mounted && token != null) {
    HapticFeedback.selectionClick();
    showAttendanceFeedback(
      messenger,
      'Selected attendance updated',
      undo: () async {
        try {
          await container.read(repositoryProvider).undoCorrection(token!);
          container.invalidate(snapshotProvider);
        } catch (e) {
          showAttendanceFeedback(messenger, 'Undo failed: $e');
        }
      },
    );
  }
}

Future<void> selectToday(
  BuildContext context,
  WidgetRef ref,
  List<LectureRow> rows,
  Map<int, SubjectRow> subjects,
) async {
  final selected = <int>{};
  final result = await showDialog<List<LectureRow>>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Select today’s classes'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    if (selected.length == rows.length) {
                      selected.clear();
                    } else {
                      selected.addAll(rows.map((r) => r.id));
                    }
                  }),
                  child: const Text('Toggle all'),
                ),
                for (final r in rows)
                  CheckboxListTile(
                    value: selected.contains(r.id),
                    title: Text(subjects[r.subjectId]?.name ?? 'Class'),
                    subtitle: Text('${timeLabel(r.startMinute)} · ${r.status}'),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        selected.add(r.id);
                      } else {
                        selected.remove(r.id);
                      }
                    }),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: selected.isEmpty
                ? null
                : () => Navigator.pop(
                    dialog,
                    rows.where((r) => selected.contains(r.id)).toList(),
                  ),
            child: const Text('Continue'),
          ),
        ],
      ),
    ),
  );
  if (result != null && context.mounted) {
    await correctRows(context, ref, result);
  }
}

Future<bool> confirmConflict(
  BuildContext context,
  SemesterSnapshot data,
  int weekday,
  int start,
  int end, {
  int? exclude,
}) async {
  final conflicts = data.slots
      .where(
        (s) =>
            s.id != exclude &&
            s.active &&
            s.weekday == weekday &&
            start < s.endMinute &&
            s.startMinute < end,
      )
      .toList();
  if (conflicts.isEmpty) {
    return true;
  }
  return confirm(
    context,
    'Overlapping classes',
    'This weekly pattern overlaps ${conflicts.length} other slot(s). Continue only if this is intentional.',
    action: 'Save anyway',
  );
}

class HistoryCalendar extends StatelessWidget {
  const HistoryCalendar({
    super.key,
    required this.month,
    required this.rows,
    required this.selectedDay,
    required this.onMonth,
    required this.onDay,
    this.earlierDates = const {},
    this.firstMonth,
    this.lastMonth,
  });
  final DateTime month;
  final List<LectureRow> rows;
  final String? selectedDay;
  final ValueChanged<DateTime> onMonth;
  final ValueChanged<String> onDay;
  final Map<String, int> earlierDates;
  final DateTime? firstMonth, lastMonth;
  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final count = DateTime(month.year, month.month + 1, 0).day;
    final offset = first.weekday - 1;
    final colors = Theme.of(context).colorScheme;
    final byDay = <String, Set<String>>{};
    for (final row in rows) {
      (byDay[row.day] ??= <String>{}).add(row.status);
    }
    Color color(String status) => switch (status) {
      'present' => colors.primary,
      'absent' => colors.error,
      'cancelled' => colors.outline,
      'earlier' => colors.tertiary,
      _ => Colors.amber.shade800,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: firstMonth != null && !first.isAfter(firstMonth!)
                      ? null
                      : () => onMonth(DateTime(month.year, month.month - 1)),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    MaterialLocalizations.of(context).formatMonthYear(first),
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: lastMonth != null && !first.isBefore(lastMonth!)
                      ? null
                      : () => onMonth(DateTime(month.year, month.month + 1)),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: [
                for (final label in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                  Expanded(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
            for (var week = 0; week < (offset + count + 6) ~/ 7; week++)
              Row(
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final n = week * 7 + col - offset + 1;
                          if (n < 1 || n > count) {
                            return const SizedBox(height: 44);
                          }
                          final key = dayKey(
                            DateTime(month.year, month.month, n),
                          );
                          final states =
                              byDay[key] ??
                              (earlierDates.containsKey(key)
                                  ? const <String>{'earlier'}
                                  : const <String>{});
                          return Semantics(
                            label: '$key ${states.join(', ')}',
                            button: true,
                            child: InkWell(
                              onTap: () => onDay(key),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                height: 44,
                                decoration: BoxDecoration(
                                  color: selectedDay == key
                                      ? colors.primaryContainer
                                      : states.isEmpty
                                      ? null
                                      : color(states.first).withAlpha(20),
                                  border: selectedDay == key
                                      ? Border.all(color: colors.primary)
                                      : null,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '$n',
                                      style: TextStyle(
                                        fontWeight: states.isEmpty
                                            ? FontWeight.normal
                                            : FontWeight.w700,
                                        color: states.isEmpty
                                            ? colors.onSurfaceVariant
                                            : colors.onSurface,
                                      ),
                                    ),
                                    if (states.isNotEmpty)
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          for (final status in states)
                                            Container(
                                              width: 5,
                                              height: 5,
                                              margin:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 1,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: color(status),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            Wrap(
              spacing: 10,
              children: [
                for (final item in const {
                  'present': 'Present',
                  'absent': 'Absent',
                  'cancelled': 'Cancelled',
                  'pending': 'Pending',
                }.entries)
                  Text(
                    '● ${item.value}',
                    style: TextStyle(color: color(item.key), fontSize: 12),
                  ),
              ],
            ),
            if (earlierDates.isNotEmpty)
              Text(
                '● Earlier timetable (not individual attendance)',
                style: TextStyle(color: color('earlier'), fontSize: 12),
              ),
            if (selectedDay != null)
              TextButton(
                onPressed: () => onDay(selectedDay!),
                child: const Text('Show all dates'),
              ),
          ],
        ),
      ),
    );
  }
}
