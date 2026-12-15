import 'package:flutter/material.dart';
import '../core/calendar.dart';
import '../core/database.dart';
import '../core/repository.dart';

class TimetableEntry {
  const TimetableEntry(
    this.subject,
    this.day,
    this.start,
    this.end,
    this.room,
    this.status,
    this.slot,
    this.extra,
  );
  final SubjectRow subject;
  final String day, room, status;
  final int start, end;
  final SlotRow? slot;
  final bool extra;
}

DateTime mondayOf(DateTime day) =>
    DateTime(day.year, day.month, day.day - day.weekday + 1);
DateTime shiftDate(DateTime day, int offset) =>
    DateTime(day.year, day.month, day.day + offset);

/// Read-only week projection. Stored occurrences override schedule patterns;
/// holidays suppress recurring predictions, never stored exceptions or extras.
List<TimetableEntry> timetableForDay(
  SemesterSnapshot data,
  DateTime date, {
  int? subjectId,
}) {
  final term = data.term;
  final day = dayKey(date);
  if (term == null ||
      day.compareTo(term.startDay) < 0 ||
      day.compareTo(term.endDay) > 0) {
    return [];
  }
  final subjects = {
    for (final s in data.subjects.where(
      (s) => subjectId == null || s.id == subjectId,
    ))
      s.id: s,
  };
  final patterns = {for (final s in data.patterns) s.id: s};
  final seen = <String>{};
  final entries = <TimetableEntry>[];
  String key(int id, int start, int end) => '$id/$start/$end';
  for (final row in data.lectures.where(
    (l) => l.day == day && subjects.containsKey(l.subjectId),
  )) {
    if (!seen.add(key(row.subjectId, row.startMinute, row.endMinute))) {
      continue;
    }
    entries.add(
      TimetableEntry(
        subjects[row.subjectId]!,
        day,
        row.startMinute,
        row.endMinute,
        row.room,
        row.status,
        patterns[row.slotId],
        row.slotId == null,
      ),
    );
  }
  if (!data.holidays.any((h) => h.day == day)) {
    for (final slot in data.patterns) {
      final subject = subjects[slot.subjectId];
      if (subject == null ||
          slot.weekday != date.weekday ||
          !slotApplies(slot, day) ||
          !subjectApplies(subject, day)) {
        continue;
      }
      if (!seen.add(key(slot.subjectId, slot.startMinute, slot.endMinute))) {
        continue;
      }
      final aggregated =
          day.compareTo(data.preferences[subject.id]?.cutoff ?? '') < 0;
      entries.add(
        TimetableEntry(
          subject,
          day,
          slot.startMinute,
          slot.endMinute,
          slot.room,
          aggregated ? 'earlier schedule' : 'scheduled',
          slot,
          false,
        ),
      );
    }
  }
  entries.sort((a, b) {
    final c = a.start.compareTo(b.start);
    return c != 0 ? c : a.subject.code.compareTo(b.subject.code);
  });
  return entries;
}

/// Other courses at the requested time, including future recurring instances.
List<TimetableEntry> conflictingCourses(
  SemesterSnapshot data,
  int subjectId,
  DateTime date,
  int start,
  int end,
) => timetableForDay(data, date)
    .where(
      (entry) =>
          entry.subject.id != subjectId &&
          entry.status != 'cancelled' &&
          entry.start < end &&
          start < entry.end,
    )
    .toList();

class WeeklyTimetable extends StatefulWidget {
  const WeeklyTimetable({
    super.key,
    required this.data,
    required this.now,
    required this.onEdit,
    this.subjectId,
  });
  final SemesterSnapshot data;
  final DateTime now;
  final int? subjectId;
  final ValueChanged<SlotRow> onEdit;
  @override
  State<WeeklyTimetable> createState() => _WeeklyTimetableState();
}

class _WeeklyTimetableState extends State<WeeklyTimetable>
    with AutomaticKeepAliveClientMixin<WeeklyTimetable> {
  @override
  bool get wantKeepAlive => true;

  late DateTime _selected = _clamp(widget.now);
  bool _week = false;
  DateTime _clamp(DateTime d) {
    final term = widget.data.term!;
    final key = dayKey(d);
    return key.compareTo(term.startDay) < 0
        ? parseDay(term.startDay)
        : key.compareTo(term.endDay) > 0
        ? parseDay(term.endDay)
        : parseDay(key);
  }

  @override
  void didUpdateWidget(covariant WeeklyTimetable oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selected = oldWidget.data.term?.id != widget.data.term?.id
        ? _clamp(widget.now)
        : _clamp(_selected);
  }

  void _move(int n) =>
      setState(() => _selected = _clamp(shiftDate(_selected, n * 7)));
  Color _subjectColor(BuildContext context, int id) {
    final c = Theme.of(context).colorScheme;
    final palette = [c.primary, c.tertiary, c.secondary, c.onSurfaceVariant];
    return palette[id.abs() % palette.length];
  }

  String _status(TimetableEntry e) => switch (e.status) {
    'present' => 'Present',
    'absent' => 'Absent',
    'cancelled' => 'Cancelled',
    'earlier schedule' => 'Earlier timetable · attendance unknown',
    'pending' =>
      hasStarted(e.day, e.start, widget.now) ? 'Unmarked' : 'Scheduled',
    _ => 'Scheduled',
  };
  void _open(TimetableEntry e) {
    if (e.slot?.active == true && !e.extra && e.status != 'earlier schedule') {
      widget.onEdit(e.slot!);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.subject.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text('${e.subject.code} · ${e.day}'),
              Text(
                '${timeLabel(e.start)}–${timeLabel(e.end)}${e.room.isEmpty ? '' : ' · ${e.room}'}',
              ),
              const SizedBox(height: 8),
              Text('${_status(e)}${e.extra ? ' · Extra class' : ''}'),
              const SizedBox(height: 8),
              Text(
                e.extra
                    ? 'Manage upcoming extras below the timetable.'
                    : 'This historical date is read-only. Manage weekly patterns to correct the schedule.',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _classTile(TimetableEntry e, {bool compact = false}) {
    final colors = Theme.of(context).colorScheme;
    final color = e.status == 'cancelled'
        ? colors.outline
        : _subjectColor(context, e.subject.id);
    return Material(
      color: Color.alphaBlend(color.withAlpha(19), colors.surface),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(e),
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color, width: 3)),
            borderRadius: BorderRadius.circular(12),
          ),
          padding: EdgeInsets.all(compact ? 7 : 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                compact ? e.subject.code : e.subject.name,
                maxLines: compact ? 2 : null,
                overflow: compact
                    ? TextOverflow.ellipsis
                    : TextOverflow.visible,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  decoration: e.status == 'cancelled'
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
              Text(
                compact
                    ? timeLabel(e.end)
                    : '${e.subject.code} · ${timeLabel(e.start)}–${timeLabel(e.end)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (e.room.isNotEmpty)
                Text(
                  e.room,
                  maxLines: compact ? 1 : null,
                  overflow: compact
                      ? TextOverflow.ellipsis
                      : TextOverflow.visible,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (!compact ||
                  e.extra ||
                  e.status == 'cancelled' ||
                  e.status == 'earlier schedule')
                Text(
                  '${e.extra ? 'Extra · ' : ''}${_status(e)}',
                  style: TextStyle(fontSize: 11, color: color),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final term = widget.data.term!;
    final monday = mondayOf(_selected);
    final dates = List.generate(7, (i) => shiftDate(monday, i));
    final classes = [
      for (final date in dates)
        timetableForDay(widget.data, date, subjectId: widget.subjectId),
    ];
    final rows = classes[_selected.weekday - 1];
    final times = classes.expand((r) => r).map((e) => e.start).toSet().toList()
      ..sort();
    final local = MaterialLocalizations.of(context);
    final total = classes
        .expand((r) => r)
        .where((e) => e.status != 'cancelled')
        .length;
    final holidays = {for (final h in widget.data.holidays) h.day: h.label};
    final holiday = holidays[dayKey(_selected)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Class schedule',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _selected = _clamp(widget.now)),
              child: const Text('Today'),
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              tooltip: 'Previous week',
              onPressed: dayKey(monday).compareTo(term.startDay) > 0
                  ? () => _move(-1)
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    '${local.formatShortMonthDay(dates.first)} – ${local.formatShortMonthDay(dates.last)}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    '$total classes this week',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Next week',
              onPressed: dayKey(dates.last).compareTo(term.endDay) < 0
                  ? () => _move(1)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < dates.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Material(
                    color: dayKey(dates[i]) == dayKey(_selected)
                        ? colors.primaryContainer
                        : colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        final d = dates[i];
                        if (dayKey(d).compareTo(term.startDay) >= 0 &&
                            dayKey(d).compareTo(term.endDay) <= 0) {
                          setState(() {
                            _selected = d;
                            _week = false;
                          });
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Column(
                          children: [
                            Text(
                              weekdays[i],
                              style: theme.textTheme.labelSmall,
                            ),
                            Text(
                              '${dates[i].day}',
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              '${classes[i].where((e) => e.status != 'cancelled').length}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: false,
              label: Text('Day'),
              icon: Icon(Icons.view_agenda_outlined),
            ),
            ButtonSegment(
              value: true,
              label: Text('Week'),
              icon: Icon(Icons.view_week_outlined),
            ),
          ],
          selected: {_week},
          onSelectionChanged: (value) => setState(() => _week = value.first),
        ),
        const SizedBox(height: 12),
        if (_week) ...[
          Text(
            'Weekly grid · swipe sideways to see all days',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            key: PageStorageKey<String>(
              'timetable-week-grid-${term.id}-${widget.subjectId}',
            ),
            scrollDirection: Axis.horizontal,
            child: Table(
              defaultColumnWidth: const FixedColumnWidth(106),
              columnWidths: const {0: FixedColumnWidth(52)},
              defaultVerticalAlignment: TableCellVerticalAlignment.top,
              border: TableBorder(
                horizontalInside: BorderSide(color: colors.outlineVariant),
                verticalInside: BorderSide(color: colors.outlineVariant),
              ),
              children: [
                TableRow(
                  children: [
                    const SizedBox(),
                    for (var i = 0; i < 7; i++)
                      Padding(
                        padding: const EdgeInsets.all(6),
                        child: Text(
                          '${weekdays[i]} ${dates[i].day}${holidays.containsKey(dayKey(dates[i])) ? '\nHoliday' : ''}',
                          style: theme.textTheme.labelMedium,
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
                for (final time in times)
                  TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(4),
                        child: Text(
                          timeLabel(time),
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                      for (final dayRows in classes)
                        Padding(
                          padding: const EdgeInsets.all(3),
                          child: Column(
                            children: [
                              for (final e in dayRows.where(
                                (e) => e.start == time,
                              ))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 3),
                                  child: _classTile(e, compact: true),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          if (times.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No scheduled classes this week.'),
            ),
        ] else ...[
          Text(
            '${local.formatFullDate(_selected)} · ${rows.where((e) => e.status != 'cancelled').length} ${rows.where((e) => e.status != 'cancelled').length == 1 ? 'class' : 'classes'}',
            style: theme.textTheme.titleMedium,
          ),
          if (holiday != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Holiday · $holiday',
                style: TextStyle(color: colors.primary),
              ),
            ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.event_available_outlined,
                      size: 32,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 6),
                    const Text('No classes scheduled'),
                  ],
                ),
              ),
            ),
          for (final e in rows)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 54,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            timeLabel(e.start),
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            timeLabel(e.end),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(child: _classTile(e)),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
