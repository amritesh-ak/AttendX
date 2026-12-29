import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/calendar.dart';
import '../core/database.dart';
import '../core/import_data.dart';
import '../core/providers.dart';
import 'catalog_picker.dart';
import 'catalog_reminder.dart';
import '../core/reminders.dart' show dailyCheckMinute;
import '../core/smart_advice.dart';
import 'smart_widgets.dart';
import 'earlier_attendance.dart';
import 'weekly_timetable.dart';
import '../core/platform.dart';
import '../core/repository.dart';
import '../core/tabular_import.dart';
import 'forms.dart';
import 'branding.dart';
import 'feedback.dart';
import 'product_screens.dart';

String _percent(double? p) => p == null ? 'N/A' : '${p.toStringAsFixed(1)}%';
String _titleStatus(LectureRow l, DateTime now) => switch (l.status) {
  'present' =>
    hasStarted(l.day, l.startMinute, now) ? 'Present' : 'Planned present',
  'absent' => 'Absent',
  'cancelled' => 'Cancelled',
  _ =>
    hasEnded(l.day, l.endMinute, now)
        ? 'Pending'
        : hasStarted(l.day, l.startMinute, now)
        ? 'In progress'
        : 'Scheduled',
};

Widget _section(BuildContext context, String title, {String? subtitle}) =>
    Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );

Widget _content(WidgetRef ref, Widget Function(SemesterSnapshot) builder) => ref
    .watch(snapshotProvider)
    .when(
      data: builder,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load local attendance data.'),
              const SizedBox(height: 8),
              Text('$error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => ref.invalidate(snapshotProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );

Widget _panel(
  BuildContext context,
  Widget child, {
  EdgeInsetsGeometry padding = const EdgeInsets.all(14),
  Color? color,
}) {
  final scheme = Theme.of(context).colorScheme;
  return Card(
    color: color ?? scheme.surface,
    child: Padding(padding: padding, child: child),
  );
}

String _budgetLabel(int? value) => value?.toString() ?? 'N/A';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).asData?.value ?? DateTime.now();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const AttendXWordmark(),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      bottomNavigationBar: const ProductNav(index: 0),
      body: SafeArea(
        child: _content(ref, (data) {
          final term = data.term;
          if (term == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.school_outlined,
                      size: 56,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Your attendance, sorted.',
                      style: theme.textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Set up your semester and timetable. Your attendance stays on this device.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () => context.push('/setup'),
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text('Set up semester'),
                    ),
                  ],
                ),
              ),
            );
          }
          final today = dayKey(now);
          final todays = data.lectures.where((l) => l.day == today).toList();
          final previous = data.previousPending(now);
          final pendingToday = todays
              .where((l) => l.status == 'pending')
              .toList();
          final startedPending = pendingToday
              .where((l) => hasStarted(l.day, l.startMinute, now))
              .toList();
          final nightlyPending = pendingToday
              .where((l) => l.endMinute <= dailyCheckMinute)
              .toList();
          final upcoming = todays
              .where(
                (l) =>
                    l.status != 'cancelled' &&
                    !hasStarted(l.day, l.startMinute, now),
              )
              .toList();
          final nextId = upcoming.isEmpty ? null : upcoming.first.id;
          final subjects = {for (final s in data.subjects) s.id: s};
          final holiday = data.holidays.where((h) => h.day == today).toList();
          final budgets = data.subjects
              .map((s) => data.budget(s, now))
              .toList();
          final present = budgets.fold<int>(0, (sum, b) => sum + b.present);
          final conducted = budgets.fold<int>(0, (sum, b) => sum + b.conducted);
          final future = budgets.fold<int>(0, (sum, b) => sum + b.future);
          final incomplete = budgets.any(
            (b) => b.pending > 0 || !b.historyKnown,
          );
          final attendance = conducted == 0
              ? null
              : 100.0 * present / conducted;
          return PageStorage(
            bucket: smartPageBucket,
            child: RefreshIndicator(
              onRefresh: () => ref.refresh(snapshotProvider.future),
              child: ListView(
                key: const PageStorageKey<String>('home-scroll'),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => context.push('/setup'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              term.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Icon(Icons.expand_more),
                        ],
                      ),
                    ),
                  ),
                  Text(
                    MaterialLocalizations.of(context).formatFullDate(now),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _panel(
                    context,
                    Row(
                      children: [
                        SizedBox(
                          width: 100,
                          height: 100,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox.expand(
                                child: CircularProgressIndicator(
                                  value: (attendance ?? 0) / 100,
                                  strokeWidth: 7,
                                  backgroundColor:
                                      colors.surfaceContainerHighest,
                                  strokeCap: StrokeCap.round,
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        _percent(attendance),
                                        style: theme.textTheme.titleLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'Recorded',
                                        style: theme.textTheme.labelSmall,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Attendance overview',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              _metric(
                                context,
                                'Present / conducted',
                                '$present / $conducted',
                              ),
                              _metric(context, 'Future classes', '$future'),
                              _metric(
                                context,
                                'Subjects',
                                '${data.subjects.length}',
                              ),
                              if (incomplete)
                                Text(
                                  'Records incomplete',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (previous.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _panel(
                      context,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.fact_check_outlined,
                                size: 21,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  '${previous.length} previous lectures pending',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 2,
                            children: [
                              FilledButton(
                                onPressed: () =>
                                    markPrevious(context, ref, previous),
                                child: const Text('Mark previous present'),
                              ),
                              TextButton(
                                onPressed: () => context.push('/pending'),
                                child: const Text('Review'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      color: colors.primaryContainer.withValues(alpha: .40),
                    ),
                  ],
                  _section(
                    context,
                    'Today’s classes',
                    subtitle:
                        '${todays.length} scheduled · ${pendingToday.length} unmarked',
                  ),
                  if (now.hour * 60 + now.minute >= dailyCheckMinute &&
                      nightlyPending.isNotEmpty)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.nightlight_outlined),
                        title: const Text('Finish today’s attendance'),
                        subtitle: Text(
                          '${nightlyPending.length} unmarked · Tap to review',
                        ),
                        onTap: () =>
                            selectToday(context, ref, nightlyPending, subjects),
                      ),
                    ),
                  if (todays.isNotEmpty &&
                      pendingToday.isEmpty &&
                      upcoming.isEmpty)
                    const Text('All caught up!'),
                  if (todays.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () =>
                            selectToday(context, ref, todays, subjects),
                        icon: const Icon(Icons.checklist),
                        label: const Text('Select classes'),
                      ),
                    ),
                  if (holiday.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Holiday: ${holiday.first.label}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  if (todays.isEmpty)
                    _panel(context, const Text('No classes scheduled today.')),
                  if (startedPending.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: FilledButton.icon(
                        onPressed: () =>
                            markRemaining(context, ref, startedPending),
                        icon: const Icon(Icons.done_all),
                        label: const Text('Mark started classes present'),
                      ),
                    ),
                  for (final lecture in todays)
                    _TodayClass(
                      lecture: lecture,
                      subject: subjects[lecture.subjectId]!,
                      data: data,
                      now: now,
                      isNext: lecture.id == nextId,
                      onTap: () => _lectureActions(context, ref, lecture, now),
                    ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: data.subjects.isEmpty
                          ? null
                          : () async {
                              final subject = await chooseSubject(
                                context,
                                data.subjects,
                              );
                              if (subject != null && context.mounted) {
                                await extraForm(context, ref, term, subject);
                              }
                            },
                      icon: const Icon(Icons.add),
                      label: const Text('Extra class'),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(child: _section(context, 'Subjects')),
                      TextButton(
                        onPressed: () => context.go('/subjects'),
                        child: const Text('View all'),
                      ),
                    ],
                  ),
                  if (data.subjects.isEmpty)
                    _panel(
                      context,
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Add your first subject'),
                        trailing: const Icon(Icons.add),
                        onTap: () => subjectForm(context, ref, term),
                      ),
                    ),
                  if (data.subjects.isNotEmpty)
                    _panel(
                      context,
                      Column(
                        children: [
                          for (var i = 0; i < data.subjects.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _SubjectSummary(
                              data: data,
                              subject: data.subjects[i],
                              now: now,
                            ),
                          ],
                        ],
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                    ),
                  if (data.subjects.isNotEmpty && data.slots.isEmpty)
                    TextButton.icon(
                      onPressed: () => context.go('/timetable'),
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: const Text('Set up weekly classes'),
                    ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

Widget _metric(BuildContext context, String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 2),
  child: Row(
    children: [
      Expanded(
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
    ],
  ),
);

class _SubjectSummary extends StatelessWidget {
  const _SubjectSummary({
    required this.data,
    required this.subject,
    required this.now,
  });
  final SemesterSnapshot data;
  final SubjectRow subject;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final b = data.budget(subject, now);
    final effective = b.effective;
    final positive = effective != null && effective > 0;
    final safeColor = effective == null
        ? colors.onSurfaceVariant
        : positive
        ? colors.primary
        : colors.error;
    final pct = b.percentage;
    final below =
        b.conducted > 0 && b.present * 100 < subject.threshold * b.conducted;
    final description = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          subject.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${subject.code} · ${precisePercentage(pct, subject.threshold)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: below ? colors.error : colors.onSurfaceVariant,
          ),
        ),
        if (b.pending > 0 || !b.historyKnown)
          Text(
            b.historyKnown ? '${b.pending} pending' : 'History incomplete',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
      ],
    );
    final safe = _BudgetNumber(
      label: 'Safe bunks',
      value: _budgetLabel(effective),
      color: safeColor,
    );
    final estimate = _BudgetNumber(
      label: 'Sem. est.',
      value: _budgetLabel(b.semester),
      color: colors.onSurfaceVariant,
    );
    final marker = Container(
      width: 3,
      height: 46,
      decoration: BoxDecoration(
        color: below ? colors.error : colors.primary,
        borderRadius: BorderRadius.circular(4),
      ),
    );
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => context.push('/subject/${subject.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 280 ||
                MediaQuery.textScalerOf(context).scale(14) > 20;
            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      marker,
                      const SizedBox(width: 10),
                      Expanded(child: description),
                      Icon(
                        Icons.chevron_right,
                        size: 17,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: safe),
                      Expanded(child: estimate),
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: [
                marker,
                const SizedBox(width: 10),
                Expanded(child: description),
                const SizedBox(width: 6),
                safe,
                const SizedBox(width: 8),
                estimate,
                Icon(
                  Icons.chevron_right,
                  size: 17,
                  color: colors.onSurfaceVariant,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BudgetNumber extends StatelessWidget {
  const _BudgetNumber({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
      Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    ],
  );
}

class _TodayClass extends StatelessWidget {
  const _TodayClass({
    required this.lecture,
    required this.subject,
    required this.data,
    required this.now,
    required this.onTap,
    this.isNext = false,
  });
  final LectureRow lecture;
  final SubjectRow subject;
  final SemesterSnapshot data;
  final DateTime now;
  final VoidCallback onTap;
  final bool isNext;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final b = data.budget(subject, now);
    final upcoming = !hasStarted(lecture.day, lecture.startMinute, now);
    final status = _titleStatus(lecture, now);
    final safe = safeForLecture(data, subject, lecture, now);
    final cost = upcomingCost(data, lecture, now);
    final projection = nextProjection(b);
    final color = switch (lecture.status) {
      'present' => colors.primary,
      'absent' => colors.error,
      _ => colors.onSurfaceVariant,
    };
    return _panel(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isNext)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'NEXT CLASS · In ${lecture.startMinute - now.hour * 60 - now.minute} min',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          InkWell(
            onTap: onTap,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${subject.code} · ${subject.name}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${timeLabel(lecture.startMinute)}–${timeLabel(lecture.endMinute)}${lecture.room.isEmpty ? '' : ' · ${lecture.room}'}${lecture.slotId == null ? ' · Extra' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 100),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: Text(
                      status,
                      key: ValueKey(status),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
          if (upcoming && lecture.status != 'cancelled')
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(
                b.effective == null
                    ? 'Review previous attendance'
                    : safe
                    ? ((b.effective ?? 0) == cost
                          ? 'Last safe bunk (shared subject budget)'
                          : 'Safe to bunk · ${b.effective} shared')
                    : b.pending > 0
                    ? 'Resolve pending attendance before bunking'
                    : 'Must attend if earlier classes are missed',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: safe ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ),
          if (isNext && b.historyKnown && lecture.status == 'pending')
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'If present: ${precisePercentage(projection.$1, subject.threshold)} · If absent: ${precisePercentage(projection.$2, subject.threshold)} (recorded only)',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (lecture.status == 'pending') ...[
            const SizedBox(height: 4),
            QuickAttendance(lecture: lecture, now: now),
          ],
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    );
  }
}

class SubjectsScreen extends ConsumerStatefulWidget {
  const SubjectsScreen({super.key});
  @override
  ConsumerState<SubjectsScreen> createState() => _SubjectsScreenState();
}

class _SubjectsScreenState extends ConsumerState<SubjectsScreen> {
  String _sort = 'code';
  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider).asData?.value ?? DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Subjects')),
      bottomNavigationBar: const ProductNav(index: 1),
      body: SafeArea(
        child: _content(ref, (data) {
          final term = data.term;
          if (term == null) {
            return Center(
              child: FilledButton(
                onPressed: () => context.push('/setup'),
                child: const Text('Set up semester'),
              ),
            );
          }
          final ordered = [...data.subjects]
            ..sort((a, b) {
              final aa = data.budget(a, now), bb = data.budget(b, now);
              final result = switch (_sort) {
                'attendance' => (aa.percentage ?? -1).compareTo(
                  bb.percentage ?? -1,
                ),
                'bunks' => (aa.effective ?? -1).compareTo(bb.effective ?? -1),
                _ => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
              };
              return result == 0 ? a.code.compareTo(b.code) : result;
            });
          return PageStorage(
            bucket: smartPageBucket,
            child: ListView(
              key: const PageStorageKey('subjects-scroll'),
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${data.subjects.length} subjects',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => subjectForm(context, ref, term),
                      icon: const Icon(Icons.add),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButton<String>(
                  value: _sort,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                      value: 'code',
                      child: Text('Sort: subject name'),
                    ),
                    DropdownMenuItem(
                      value: 'attendance',
                      child: Text('Sort: lowest attendance'),
                    ),
                    DropdownMenuItem(
                      value: 'bunks',
                      child: Text('Sort: fewest safe bunks'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _sort = value);
                    }
                  },
                ),
                const Text(
                  'Safe bunks are earned. Semester estimates depend on future classes.',
                ),
                const SizedBox(height: 10),
                if (data.subjects.isEmpty) const Text('No subjects yet.'),
                for (final subject in ordered)
                  _panel(
                    context,
                    _SubjectSummary(data: data, subject: subject, now: now),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                  ),
                TextButton(
                  onPressed: () => context.push('/setup'),
                  child: const Text('Manage semester and subjects'),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

Future<void> _lectureActions(
  BuildContext context,
  WidgetRef ref,
  LectureRow lecture,
  DateTime now,
) async {
  final started = hasStarted(lecture.day, lecture.startMinute, now);
  final data = ref.read(snapshotProvider).asData?.value;
  final matches =
      data?.subjects.where((s) => s.id == lecture.subjectId).toList() ??
      <SubjectRow>[];
  final subject = matches.isEmpty ? null : matches.first;
  final budget = subject == null ? null : data?.budget(subject, now);
  final preview =
      budget != null && budget.historyKnown && lecture.status == 'pending'
      ? nextProjection(budget)
      : null;
  final result = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                '${lecture.day} · ${timeLabel(lecture.startMinute)}–${timeLabel(lecture.endMinute)}',
              ),
              subtitle: Text(
                started
                    ? 'Record or correct attendance'
                    : 'Present/Absent unlock when the lecture starts.',
              ),
            ),
            if (preview != null && subject != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Text(
                  'From recorded totals only: Present → ${precisePercentage(preview.$1, subject.threshold)} · Absent → ${precisePercentage(preview.$2, subject.threshold)}. Other unmarked or future classes are excluded from these projections.',
                ),
              ),
            if (started)
              ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: const Text('Mark Present'),
                onTap: () => Navigator.pop(sheet, 'present'),
              ),
            if (started)
              ListTile(
                leading: const Icon(Icons.cancel_outlined),
                title: const Text('Mark Absent'),
                onTap: () => Navigator.pop(sheet, 'absent'),
              ),
            if (lecture.day.compareTo(dayKey(now)) <= 0)
              ListTile(
                leading: const Icon(Icons.event_busy),
                title: const Text('Mark Cancelled'),
                onTap: () => Navigator.pop(sheet, 'cancelled'),
              ),
            if (lecture.status != 'pending')
              ListTile(
                leading: const Icon(Icons.undo),
                title: const Text('Reset to unmarked'),
                onTap: () => Navigator.pop(sheet, 'pending'),
              ),
            if (lecture.slotId == null)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete extra lecture'),
                onTap: () => Navigator.pop(sheet, 'delete'),
              ),
          ],
        ),
      ),
    ),
  );
  if (result == null || !context.mounted) {
    return;
  }
  if (result == 'delete') {
    if (!await confirm(
          context,
          'Delete lecture?',
          'This also removes its attendance record.',
          action: 'Delete',
        ) ||
        !context.mounted) {
      return;
    }
    await mutate(context, ref, (repo) => repo.deleteExtra(lecture.id));
  } else {
    await applyCorrection(context, ref, [lecture], result);
  }
}

/// Review is a subject chooser, not a second global history page.
class PendingScreen extends ConsumerWidget {
  const PendingScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).asData?.value ?? DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Previous attendance')),
      body: SafeArea(
        child: _content(ref, (data) {
          final previous = data.previousPending(now);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                previous.isEmpty
                    ? 'All caught up!'
                    : '${previous.length} previous lectures pending',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (previous.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text(
                  'Review each subject’s absences and cancellations first, then mark the remaining classes present.',
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => markPrevious(context, ref, previous),
                  icon: const Icon(Icons.done_all),
                  label: const Text('Mark previous present'),
                ),
                const SizedBox(height: 14),
                for (final subject in data.subjects.where(
                  (s) => previous.any((l) => l.subjectId == s.id),
                ))
                  Card(
                    child: ListTile(
                      title: Text(subject.name),
                      subtitle: Text(
                        '${subject.code} · ${data.previousPending(now, subjectId: subject.id).length} pending',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push(
                        '/subject/${subject.id}/history?pending=1',
                      ),
                    ),
                  ),
              ],
              if (previous.isEmpty)
                const Text('No unmarked lectures from previous days.'),
            ],
          );
        }),
      ),
    );
  }
}

class SubjectScreen extends ConsumerWidget {
  const SubjectScreen({super.key, required this.id});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).asData?.value ?? DateTime.now();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Subject details')),
      body: SafeArea(
        child: _content(ref, (data) {
          final matches = data.subjects.where((s) => s.id == id);
          final term = data.term;
          if (term == null || matches.isEmpty) {
            return const Center(
              child: Text('Subject not found in active semester.'),
            );
          }
          final subject = matches.first;
          final stats = data.stats(subject, now);
          final b = data.budget(subject, now);
          final recovery = b.recovery;
          final previous = data.previousPending(now, subjectId: id);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                subject.code,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.primary,
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      subject.name,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit subject',
                    onPressed: () =>
                        subjectForm(context, ref, term, subject: subject),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
              Text(
                'Required attendance: ${subject.threshold}%',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              _panel(
                context,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      precisePercentage(stats.percentage, subject.threshold),
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text('Recorded attendance'),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: (stats.percentage ?? 0) / 100,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _BudgetNumber(
                            label: 'Present',
                            value: '${stats.present}',
                            color: colors.primary,
                          ),
                        ),
                        Expanded(
                          child: _BudgetNumber(
                            label: 'Absent',
                            value: '${stats.absent}',
                            color: colors.error,
                          ),
                        ),
                        Expanded(
                          child: _BudgetNumber(
                            label: 'Conducted',
                            value: '${stats.total}',
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              _panel(
                context,
                Row(
                  children: [
                    Expanded(
                      child: _BudgetNumber(
                        label: 'Safe bunks now',
                        value: _budgetLabel(b.effective),
                        color: (b.effective ?? 0) > 0
                            ? colors.primary
                            : colors.onSurface,
                      ),
                    ),
                    SizedBox(
                      height: 46,
                      child: VerticalDivider(color: colors.outlineVariant),
                    ),
                    Expanded(
                      child: _BudgetNumber(
                        label: 'Semester estimate',
                        value: _budgetLabel(b.semester),
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => explainBudget(context, b),
                  icon: const Icon(Icons.info_outline),
                  label: const Text('How are bunks calculated?'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Text(
                  '${b.future} future classes · ${b.expectedTotal} expected conducted. Semester bunks are estimates, not guaranteed.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              if (b.pending > 0)
                _panel(
                  context,
                  Text(
                    '${b.pending} unresolved lectures count as possible absences for bunk safety.',
                  ),
                  color: colors.surfaceContainerLow,
                ),
              if (data.hasConflictingRecords(id))
                _panel(
                  context,
                  const Text(
                    'Overlapping attendance records found. Review and cancel the duplicate in Previous attendance; bunk advice is withheld.',
                  ),
                ),
              if (data.preferences[id]?.historyKnown == false)
                _panel(
                  context,
                  const Text(
                    'Earlier aggregate attendance is unknown. Enter totals before relying on advice.',
                  ),
                ),
              if (b.recoveryPossible == false)
                _panel(
                  context,
                  Text(
                    '${b.pending > 0 ? 'Worst case if pending classes were missed' : 'Attendance shortage'}: even attending every remaining scheduled class reaches only ${precisePercentage(b.maximum, subject.threshold)}.',
                    style: TextStyle(color: colors.error),
                  ),
                  color: colors.errorContainer,
                ),
              if (recovery != null && recovery > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Attend the next $recovery consecutive classes to reach ${subject.threshold}% (worst case for pending records).',
                  ),
                ),
              if (data.preferences[id]?.cutoff.isNotEmpty == true) ...[
                if (data.preferences[id]!.historyKnown)
                  Text(
                    'Earlier totals before ${data.preferences[id]!.cutoff}: ${data.preferences[id]!.priorPresent} present, ${data.preferences[id]!.priorAbsent} absent',
                  ),
              ],
              _section(context, 'Manage subject'),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.history),
                  title: const Text('Previous attendance'),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Enter or correct earlier attendance'),
                      if (previous.isNotEmpty)
                        Text('${previous.length} previous lectures pending'),
                    ],
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/subject/$id/history'),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_month_outlined),
                  title: const Text('Edit weekly classes'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/timetable?subject=$id'),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: const Text('Add extra class'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => extraForm(context, ref, term, subject),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: Text(
                    'Delete subject',
                    style: TextStyle(color: colors.error),
                  ),
                  onTap: () async {
                    if (await confirm(
                          context,
                          'Delete ${subject.code}?',
                          'This permanently deletes its timetable and attendance records.',
                          action: 'Delete',
                        ) &&
                        context.mounted) {
                      final router = GoRouter.of(context);
                      if (await mutate(
                        context,
                        ref,
                        (repo) => repo.deleteSubject(id),
                      )) {
                        router.go('/subjects');
                      }
                    }
                  },
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class SubjectHistoryScreen extends ConsumerStatefulWidget {
  const SubjectHistoryScreen({
    super.key,
    required this.id,
    this.initialPending = false,
  });
  final int id;
  final bool initialPending;
  @override
  ConsumerState<SubjectHistoryScreen> createState() =>
      _SubjectHistoryScreenState();
}

class _SubjectHistoryScreenState extends ConsumerState<SubjectHistoryScreen> {
  late String _filter = widget.initialPending ? 'pending' : 'all';
  late bool _calendar = !widget.initialPending;
  bool _totals = false;
  bool _selecting = false;
  String? _day;
  DateTime? _month;
  final Set<int> _selected = {};
  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider).asData?.value ?? DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Previous attendance')),
      body: SafeArea(
        child: _content(ref, (data) {
          final matches = data.subjects.where((s) => s.id == widget.id);
          if (matches.isEmpty) {
            return const Center(
              child: Text('Subject not found in active semester.'),
            );
          }
          final subject = matches.first;
          final previous = data.previousPending(now, subjectId: subject.id);
          final history = data
              .forSubject(subject.id)
              .where(
                (l) =>
                    hasStarted(l.day, l.startMinute, now) ||
                    (l.day == dayKey(now) && l.status == 'cancelled'),
              )
              .toList()
              .reversed
              .toList();
          final term = data.term!;
          final today = dayKey(now);
          final lastDay = today.compareTo(term.endDay) > 0
              ? term.endDay
              : today.compareTo(term.startDay) < 0
              ? term.startDay
              : today;
          final firstMonth = DateTime(
            parseDay(term.startDay).year,
            parseDay(term.startDay).month,
          );
          final lastMonth = DateTime(
            parseDay(lastDay).year,
            parseDay(lastDay).month,
          );
          final candidate = _month ?? lastMonth;
          final month = candidate.isBefore(firstMonth)
              ? firstMonth
              : candidate.isAfter(lastMonth)
              ? lastMonth
              : candidate;
          final monthKey = dayKey(month).substring(0, 7);
          final pref = data.preferences[subject.id];
          final cutoff = pref?.cutoff ?? '';
          final earlierDates = earlierScheduledDates(data, subject, cutoff);
          final rows = history
              .where(
                (l) =>
                    (_filter == 'all' || l.status == _filter) &&
                    (!_calendar ||
                        (_day == null
                            ? l.day.startsWith(monthKey)
                            : l.day == _day)),
              )
              .toList();
          final selected = rows.where((l) => _selected.contains(l.id)).toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${subject.code} · ${subject.name}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (previous.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => markPrevious(context, ref, previous),
                  icon: const Icon(Icons.done_all),
                  label: Text('Mark ${previous.length} previous present'),
                ),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('List'),
                    selected: !_calendar,
                    onSelected: (_) => setState(() {
                      _calendar = false;
                      _day = null;
                      _selected.clear();
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Calendar'),
                    selected: _calendar,
                    onSelected: (_) => setState(() {
                      _calendar = true;
                      _selected.clear();
                    }),
                  ),
                  FilterChip(
                    label: const Text('Select'),
                    selected: _selecting,
                    onSelected: (v) => setState(() {
                      _selecting = v;
                      _selected.clear();
                    }),
                  ),
                ],
              ),
              if (_calendar) ...[
                HistoryCalendar(
                  month: month,
                  rows: history,
                  earlierDates: earlierDates,
                  firstMonth: firstMonth,
                  lastMonth: lastMonth,
                  selectedDay: _day,
                  onMonth: (m) => setState(() {
                    _month = m;
                    _day = null;
                    _selected.clear();
                  }),
                  onDay: (d) => setState(() {
                    _day = _day == d ? null : d;
                    _selected.clear();
                  }),
                ),
                if (_day != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Selected date: $_day',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                if (_day != null && earlierDates.containsKey(_day)) ...[
                  const Text(
                    'Earlier schedule only. These dates are not individual attendance records.',
                  ),
                  for (final entry in timetableForDay(
                    data,
                    parseDay(_day!),
                    subjectId: subject.id,
                  ).where((e) => e.status == 'earlier schedule'))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_note_outlined),
                      title: Text(
                        '${timeLabel(entry.start)}–${timeLabel(entry.end)}',
                      ),
                      subtitle: Text(
                        entry.room.isEmpty
                            ? 'Attendance not recorded by date'
                            : '${entry.room} · Attendance not recorded by date',
                      ),
                    ),
                ],
              ],
              if (!widget.initialPending || _calendar) ...[
                if (pref != null && cutoff.isNotEmpty)
                  _panel(
                    context,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Before $cutoff',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          pref.historyKnown
                              ? '${pref.priorPresent} attended · ${pref.priorAbsent} missed (totals only)'
                              : 'Earlier totals not entered. Bunk advice is unavailable.',
                        ),
                        if (!pref.historyKnown && earlierDates.isNotEmpty)
                          TextButton.icon(
                            icon: const Icon(Icons.calendar_month_outlined),
                            label: const Text(
                              'Track earlier dates individually',
                            ),
                            onPressed: () async {
                              if (!await confirm(
                                    context,
                                    'Reconstruct earlier timetable?',
                                    'The available timetable will generate unmarked classes before $cutoff. Review every date, add missing classes and cancel classes that did not happen. Continue only if you can verify the earlier schedule.',
                                    action: 'Track by date',
                                  ) ||
                                  !context.mounted) {
                                return;
                              }
                              if (await mutate(
                                    context,
                                    ref,
                                    (repo) => repo.reopenUnknownHistory(
                                      subject.id,
                                      cutoff,
                                      DateTime.now(),
                                    ),
                                  ) &&
                                  mounted) {
                                setState(() {
                                  _totals = false;
                                  _selected.clear();
                                  _day = null;
                                  _calendar = true;
                                  _month = firstMonth;
                                  _filter = 'all';
                                });
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                TextButton.icon(
                  onPressed: () => setState(() {
                    _totals = !_totals;
                    _selected.clear();
                    _selecting = false;
                  }),
                  icon: Icon(
                    _totals ? Icons.expand_less : Icons.calculate_outlined,
                  ),
                  label: Text(
                    _totals ? 'Hide earlier totals' : 'Enter earlier totals',
                  ),
                ),
                if (_totals)
                  EarlierTotalsPanel(
                    key: ValueKey(
                      '${subject.id}/$cutoff/${pref?.priorPresent}/${pref?.priorAbsent}/${pref?.historyKnown}',
                    ),
                    data: data,
                    subject: subject,
                    now: now,
                  ),
              ],
              DropdownButton<String>(
                value: _filter,
                isExpanded: true,
                items: [
                  for (final item in const {
                    'all': 'All records',
                    'pending': 'Unmarked',
                    'present': 'Marked present',
                    'absent': 'Marked absent',
                    'cancelled': 'Marked cancelled',
                  }.entries)
                    DropdownMenuItem(value: item.key, child: Text(item.value)),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _filter = value;
                      _selected.clear();
                    });
                  }
                },
              ),
              if (_selecting)
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => setState(
                        () => _selected.addAll(rows.map((l) => l.id)),
                      ),
                      child: const Text('Select visible'),
                    ),
                    FilledButton(
                      onPressed: selected.isEmpty
                          ? null
                          : () async {
                              await correctRows(context, ref, selected);
                              if (mounted) {
                                setState(() {
                                  _selected.clear();
                                  _selecting = false;
                                });
                              }
                            },
                      child: Text('Edit ${selected.length} selected'),
                    ),
                  ],
                ),
              if (rows.isEmpty) const Text('No matching attendance records.'),
              for (final lecture in rows)
                _panel(
                  context,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_selecting)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _selected.contains(lecture.id),
                          title: Text(lecture.day),
                          subtitle: Text(
                            '${timeLabel(lecture.startMinute)}–${timeLabel(lecture.endMinute)} · ${_titleStatus(lecture, now)}',
                          ),
                          onChanged: (value) => setState(() {
                            if (value == true) {
                              _selected.add(lecture.id);
                            } else {
                              _selected.remove(lecture.id);
                            }
                          }),
                        )
                      else ...[
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(lecture.day),
                          subtitle: Text(
                            '${timeLabel(lecture.startMinute)}–${timeLabel(lecture.endMinute)} · ${_titleStatus(lecture, now)}',
                          ),
                          trailing: const Icon(Icons.edit_outlined),
                          onTap: () =>
                              _lectureActions(context, ref, lecture, now),
                        ),
                        if (lecture.status == 'pending')
                          QuickAttendance(lecture: lecture, now: now),
                      ],
                    ],
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }
}

class SetupScreen extends ConsumerWidget {
  const SetupScreen({super.key});
  Future<void> _newTerm(BuildContext context, WidgetRef ref) async {
    final now = DateTime.now();
    await askFields(
      context,
      'New semester',
      [
        const FieldSpec('title', 'Semester name', hint: 'Mining · Semester 6'),
        FieldSpec('start', 'Start date', initial: dayKey(now), kind: 'date'),
        FieldSpec(
          'end',
          'End date',
          initial: dayKey(now.add(const Duration(days: 120))),
          kind: 'date',
        ),
      ],
      note:
          'Previous semesters are preserved. You can switch back at any time.',
      submit: saveFields(
        context,
        (repo, values) => repo.createSemester(
          values['title']!,
          values['start']!,
          values['end']!,
        ),
      ),
    );
  }

  Future<String?> _reviewTimetable(
    BuildContext context,
    TimetableImport input,
  ) {
    final conflicts = timetableConflicts(input);
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Review timetable'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  input.title,
                  style: Theme.of(dialog).textTheme.titleMedium,
                ),
                Text('${input.start} to ${input.end}'),
                const SizedBox(height: 12),
                Text(
                  '${input.subjects.length} subjects · ${input.slots.length} weekly classes · ${input.holidays.length} holidays',
                ),
                if (input.slots.isEmpty)
                  const Text(
                    'No weekly classes supplied. Add them manually after import.',
                  ),
                if (conflicts.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    '${conflicts.length} timetable overlaps. Check sections and electives before importing.',
                    style: TextStyle(color: Theme.of(dialog).colorScheme.error),
                  ),
                  for (final clash in conflicts.take(20)) Text(clash),
                  if (conflicts.length > 20)
                    const Text('Additional overlaps not shown.'),
                ],
                const SizedBox(height: 12),
                for (final subject in input.subjects) ...[
                  Text(
                    '${subject.code} · ${subject.name} (${subject.threshold}%)',
                    style: Theme.of(dialog).textTheme.titleSmall,
                  ),
                  for (final slot in input.slots.where(
                    (slot) => slot.code == subject.code,
                  ))
                    Text(
                      '${weekdays[slot.weekday - 1]} ${timeLabel(slot.start)}–${timeLabel(slot.end)} ${slot.room}',
                    ),
                  const SizedBox(height: 6),
                ],
                if (input.holidays.isNotEmpty) ...[
                  const Text('Holidays'),
                  for (final holiday in input.holidays)
                    Text('${holiday.day} · ${holiday.label}'),
                ],
                const Text(
                  'Import creates a new semester and preserves earlier semesters. Edit individual subjects and weekly times later.',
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
          TextButton(
            onPressed: () => Navigator.pop(dialog, 'choose'),
            child: const Text('Choose courses'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, 'new'),
            child: const Text('Create semester'),
          ),
        ],
      ),
    );
  }

  Future<void> _previewAndSave(
    BuildContext context,
    WidgetRef ref,
    TimetableImport input, {
    bool chooseFirst = false,
  }) async {
    final approved = chooseFirst
        ? 'choose'
        : await _reviewTimetable(context, input);
    if (approved == null || !context.mounted) {
      return;
    }
    if (approved == 'choose') {
      final codes = input.subjects.map((s) => s.code).toSet();
      final chosen = await showDialog<Set<String>>(
        context: context,
        builder: (dialog) => StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: const Text('Select your courses'),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final s in input.subjects)
                      CheckboxListTile(
                        value: codes.contains(s.code),
                        title: Text(s.code),
                        subtitle: Text(s.name),
                        onChanged: (value) => setState(() {
                          if (value == true) {
                            codes.add(s.code);
                          } else {
                            codes.remove(s.code);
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
                onPressed: codes.isEmpty
                    ? null
                    : () => Navigator.pop(dialog, codes),
                child: const Text('Review selected'),
              ),
            ],
          ),
        ),
      );
      if (chosen != null && context.mounted) {
        await _previewAndSave(
          context,
          ref,
          TimetableImport(
            input.title,
            input.start,
            input.end,
            input.subjects.where((s) => chosen.contains(s.code)).toList(),
            input.slots.where((s) => chosen.contains(s.code)).toList(),
            input.holidays,
          ),
        );
      }
    } else {
      String? cutoff;
      final today = dayKey(DateTime.now());
      if (today.compareTo(input.start) > 0) {
        final values = await askFields(
          context,
          'Start tracking',
          [
            FieldSpec(
              'cutoff',
              'First day to track individually',
              initial: today.compareTo(input.end) > 0 ? input.end : today,
              kind: 'date',
            ),
          ],
          note:
              'Choose the semester start to review every past lecture, or a later date to enter earlier totals. Earlier attendance remains unknown until entered.',
          button: 'Continue',
          submit: (values) async {
            final day = values['cutoff']!;
            if (day.compareTo(input.start) < 0 ||
                day.compareTo(input.end) > 0 ||
                day.compareTo(today) > 0) {
              throw const FormatException(
                'Choose a date inside the semester, no later than today.',
              );
            }
          },
        );
        if (values == null || !context.mounted) {
          return;
        }
        cutoff = values['cutoff'];
      }
      final saved = await mutate(
        context,
        ref,
        (repo) => repo.importTimetable(input, trackingStart: cutoff),
      );
      if (saved && context.mounted) {
        context.go('/');
      }
    }
  }

  Future<void> _importFile(BuildContext context, WidgetRef ref) async {
    try {
      final raw = await AttendXPlatform.openFile();
      if (raw != null && context.mounted) {
        await _previewAndSave(context, ref, TimetableImport.parse(raw));
      }
    } catch (error) {
      if (context.mounted) {
        showAttendanceFeedback(
          ScaffoldMessenger.of(context),
          'File import failed: $error',
        );
      }
    }
  }

  Future<void> _catalog(BuildContext context, WidgetRef ref) async {
    final input = await Navigator.of(context).push<TimetableImport>(
      MaterialPageRoute(builder: (_) => const CampusCatalogScreen()),
    );
    if (input == null || !context.mounted) return;
    final action = await showDialog<CatalogAction>(
      context: context,
      builder: (_) => const CatalogReminder(),
    );
    if (action == null || !context.mounted) return;
    await _previewAndSave(
      context,
      ref,
      input,
      chooseFirst: action == CatalogAction.choose,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Semester & subjects')),
    body: SafeArea(
      child: _content(ref, (data) {
        final term = data.term;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _section(context, 'Semester setup'),
            if (term != null) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.school_outlined),
                  title: Text(term.title),
                  subtitle: Text('${term.startDay} to ${term.endDay}'),
                  trailing: const Chip(label: Text('Active')),
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  await askFields(
                    context,
                    'Semester end date',
                    [
                      FieldSpec(
                        'end',
                        'Last teaching day',
                        initial: term.endDay,
                        kind: 'date',
                      ),
                    ],
                    note:
                        'Existing attendance is protected. Retire future patterns first if needed.',
                    submit: saveFields(
                      context,
                      (repo, values) => repo.changeSemesterEnd(
                        term,
                        values['end']!,
                        DateTime.now(),
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.edit_calendar),
                label: const Text('Edit teaching end date'),
              ),
              TextButton.icon(
                onPressed: () async {
                  if (await confirm(
                        context,
                        'Archive semester?',
                        'All attendance and timetable records will remain on this device. You can reactivate the semester at any time.',
                        action: 'Archive',
                      ) &&
                      context.mounted) {
                    await mutate(
                      context,
                      ref,
                      (repo) => repo.archiveSemester(term.id),
                    );
                  }
                },
                icon: const Icon(Icons.archive_outlined),
                label: const Text('Archive semester'),
              ),
            ],
            FilledButton.icon(
              onPressed: () => _catalog(context, ref),
              icon: const Icon(Icons.school_outlined),
              label: const Text('Choose from campus catalog'),
            ),
            OutlinedButton.icon(
              onPressed: () => _importFile(context, ref),
              icon: const Icon(Icons.file_open),
              label: const Text('Import JSON file'),
            ),
            OutlinedButton.icon(
              onPressed: () => _newTerm(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Create semester manually'),
            ),
            if (data.terms.any((t) => !t.active)) ...[
              _section(context, 'Previous semesters'),
              for (final previous in data.terms.where((t) => !t.active))
                Card(
                  child: ListTile(
                    title: Text(previous.title),
                    subtitle: Text(
                      '${previous.startDay} to ${previous.endDay}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Delete semester',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (await confirm(
                              context,
                              'Delete ${previous.title}?',
                              'All subjects, timetable and attendance in this semester will be permanently deleted. Export a backup first.',
                              action: 'Delete permanently',
                            ) &&
                            context.mounted) {
                          await mutate(
                            context,
                            ref,
                            (repo) => repo.deleteSemester(previous.id),
                          );
                        }
                      },
                    ),
                    onTap: () async {
                      if (await confirm(
                            context,
                            'Switch semester?',
                            'Activate ${previous.title}?',
                          ) &&
                          context.mounted) {
                        await mutate(
                          context,
                          ref,
                          (repo) => repo.activateSemester(previous.id),
                        );
                      }
                    },
                  ),
                ),
            ],
            if (term != null) ...[
              _section(
                context,
                'Subjects',
                subtitle:
                    'Lectures are the default. For optional tutorial/practical tracks, use an independent code such as MN321-T or MN321-P.',
              ),
              for (final subject in data.subjects) ...[
                Card(
                  child: ListTile(
                    title: Text('${subject.code} · ${subject.name}'),
                    subtitle: Text(
                      'Attendance requirement: ${subject.threshold}%',
                    ),
                    onTap: () =>
                        subjectForm(context, ref, term, subject: subject),
                    trailing: IconButton(
                      tooltip: 'Delete subject',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (await confirm(
                              context,
                              'Delete ${subject.code}?',
                              'This permanently deletes the subject, timetable slots and all its attendance records.',
                              action: 'Delete',
                            ) &&
                            context.mounted) {
                          await mutate(
                            context,
                            ref,
                            (repo) => repo.deleteSubject(subject.id),
                          );
                        }
                      },
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () =>
                        context.push('/subject/${subject.id}/history'),
                    child: Text('Earlier attendance · ${subject.code}'),
                  ),
                ),
              ],
              FilledButton.tonalIcon(
                onPressed: () => subjectForm(context, ref, term),
                icon: const Icon(Icons.add),
                label: const Text('Add subject'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.push('/timetable'),
                icon: const Icon(Icons.calendar_month_outlined),
                label: const Text('Set up weekly timetable'),
              ),
            ],
            _section(context, 'Privacy'),
            const Text(
              'No account, no cloud sync. The SQLite database stays on this device. Uninstalling or clearing app data can remove your records.',
            ),
          ],
        );
      }),
    ),
  );
}

class TimetableScreen extends ConsumerWidget {
  const TimetableScreen({super.key, this.subjectId});
  final int? subjectId;
  Future<void> _addSlot(
    BuildContext context,
    WidgetRef ref,
    SemesterSnapshot data,
    TermRow term,
  ) async {
    final matches = data.subjects.where((s) => s.id == subjectId);
    final subject = subjectId == null
        ? await chooseSubject(context, data.subjects)
        : matches.isEmpty
        ? null
        : matches.first;
    if (subject == null || !context.mounted) {
      return;
    }
    await askFields(
      context,
      'Weekly slot · ${subject.code}',
      [
        FieldSpec(
          'weekday',
          'Day of week',
          initial: '${DateTime.now().weekday}',
          kind: 'weekday',
        ),
        const FieldSpec('start', 'Start time', initial: '09:00', kind: 'time'),
        const FieldSpec('end', 'End time', initial: '10:00', kind: 'time'),
        const FieldSpec('room', 'Room (optional)', optional: true),
        FieldSpec(
          'effective',
          'Effective from',
          initial: subject.teachingStart ?? term.startDay,
          kind: 'date',
        ),
      ],
      note:
          'Defaults to the subject or semester start. If the class began later, choose its actual first effective date. Earlier classes not covered by totals will need attendance review.',
      submit: saveFields(context, (repo, values) async {
        if (!await confirmConflict(
          context,
          data,
          int.parse(values['weekday']!),
          parseTime(values['start']!),
          parseTime(values['end']!),
        )) {
          throw const FormatException('Review the conflicting weekly times.');
        }
        await repo.addSlot(
          term,
          subject.id,
          int.parse(values['weekday']!),
          parseTime(values['start']!),
          parseTime(values['end']!),
          values['room']!,
          values['effective']!,
        );
      }),
    );
  }

  Future<void> _holiday(
    BuildContext context,
    WidgetRef ref,
    TermRow term,
  ) async {
    final today = dayKey(DateTime.now());
    final initial = today.compareTo(term.startDay) < 0
        ? term.startDay
        : today.compareTo(term.endDay) > 0
        ? term.endDay
        : today;
    await askFields(
      context,
      'Add holiday',
      [
        FieldSpec('day', 'Date', initial: initial, kind: 'date'),
        const FieldSpec('label', 'Holiday name'),
      ],
      note:
          'Unmarked timetable lectures on this day are removed. Marked records and extra lectures are preserved.',
      submit: saveFields(
        context,
        (repo, values) =>
            repo.addHoliday(term, values['day']!, values['label']!),
      ),
    );
  }

  Future<void> _extendSlotHistory(
    BuildContext context,
    SemesterSnapshot data,
    TermRow term,
    SlotRow slot,
  ) async {
    final subject = data.subjects.firstWhere((s) => s.id == slot.subjectId);
    await askFields(
      context,
      'Include earlier dates',
      [
        FieldSpec(
          'start',
          'Actual pattern start',
          initial: subject.teachingStart ?? term.startDay,
          kind: 'date',
        ),
      ],
      note:
          'Only use this if the same weekday and time also applied earlier. Existing attendance and earlier totals are kept. Dates covered by earlier totals show schedule only; other past classes become unmarked and need review.',
      button: 'Include dates',
      submit: saveFields(
        context,
        (repo, values) => repo.extendSlotHistory(
          term,
          slot,
          values['start']!,
          DateTime.now(),
        ),
      ),
    );
  }

  Future<void> _editSlot(
    BuildContext context,
    SemesterSnapshot data,
    TermRow term,
    SlotRow slot,
  ) async {
    final tomorrow = dayKey(addDay(DateTime.now()));
    final initial = tomorrow.compareTo(slot.effectiveDay) < 0
        ? slot.effectiveDay
        : tomorrow.compareTo(term.startDay) < 0
        ? term.startDay
        : tomorrow;
    await askFields(
      context,
      'Edit weekly class',
      [
        FieldSpec(
          'weekday',
          'Day of week',
          initial: '${slot.weekday}',
          kind: 'weekday',
        ),
        FieldSpec(
          'start',
          'Start time',
          initial: timeLabel(slot.startMinute),
          kind: 'time',
        ),
        FieldSpec(
          'end',
          'End time',
          initial: timeLabel(slot.endMinute),
          kind: 'time',
        ),
        FieldSpec('room', 'Room', initial: slot.room, optional: true),
        FieldSpec(
          'effective',
          'Effective from',
          initial: initial,
          kind: 'date',
        ),
      ],
      note:
          'Started lectures are preserved. Use the actual effective date for the new pattern.',
      submit: saveFields(context, (repo, values) async {
        if (!await confirmConflict(
          context,
          data,
          int.parse(values['weekday']!),
          parseTime(values['start']!),
          parseTime(values['end']!),
          exclude: slot.id,
        )) {
          throw const FormatException('Review the conflicting weekly times.');
        }
        await repo.editSlot(
          term,
          slot,
          int.parse(values['weekday']!),
          parseTime(values['start']!),
          parseTime(values['end']!),
          values['room']!,
          DateTime.now(),
          effectiveDay: values['effective']!,
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Timetable')),
    bottomNavigationBar: subjectId == null ? const ProductNav(index: 2) : null,
    body: SafeArea(
      child: _content(ref, (data) {
        final term = data.term;
        if (term == null) {
          return Center(
            child: FilledButton(
              onPressed: () => context.push('/setup'),
              child: const Text('Set up semester first'),
            ),
          );
        }
        final slots = data.slots
            .where((s) => subjectId == null || s.subjectId == subjectId)
            .toList();
        final matches = data.subjects.where((s) => s.id == subjectId);
        if (subjectId != null && matches.isEmpty) {
          return const Center(child: Text('Subject not found.'));
        }
        return PageStorage(
          bucket: smartPageBucket,
          child: ListView(
            key: PageStorageKey<String>(
              'timetable-scroll-v2-${term.id}-$subjectId',
            ),
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                subjectId == null ? term.title : matches.first.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              WeeklyTimetable(
                key: ValueKey('week-${term.id}-$subjectId'),
                data: data,
                now: ref.watch(clockProvider).asData?.value ?? DateTime.now(),
                subjectId: subjectId,
                onEdit: (slot) => _editSlot(context, data, term, slot),
              ),
              const SizedBox(height: 12),
              ExpansionTile(
                key: const PageStorageKey<String>('timetable-weekly-patterns'),
                title: const Text('Manage weekly patterns'),
                subtitle: Text(
                  '${slots.length} active patterns · edit or retire',
                ),
                children: [
                  if (slots.isEmpty) const Text('No weekly classes yet.'),
                  for (var day = 1; day <= 7; day++)
                    if (slots.any((s) => s.weekday == day)) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 4),
                        child: Text(
                          weekdays[day - 1],
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      for (final slot in slots.where((s) => s.weekday == day))
                        Card(
                          child: ListTile(
                            title: Text(
                              data.subjects
                                  .firstWhere((s) => s.id == slot.subjectId)
                                  .name,
                            ),
                            subtitle: Text(
                              '${data.subjects.firstWhere((s) => s.id == slot.subjectId).code} · ${timeLabel(slot.startMinute)}–${timeLabel(slot.endMinute)}${slot.room.isEmpty ? '' : ' · ${slot.room}'}\nEffective from ${slot.effectiveDay}',
                            ),
                            onTap: () => _editSlot(context, data, term, slot),
                            trailing: PopupMenuButton<String>(
                              tooltip: 'Weekly class actions',
                              itemBuilder: (context) => [
                                if (slot.effectiveDay.compareTo(
                                      data.subjects
                                              .firstWhere(
                                                (s) => s.id == slot.subjectId,
                                              )
                                              .teachingStart ??
                                          term.startDay,
                                    ) >
                                    0)
                                  const PopupMenuItem(
                                    value: 'earlier',
                                    child: Text('Include earlier dates'),
                                  ),
                                const PopupMenuItem(
                                  value: 'retire',
                                  child: Text('Retire weekly slot'),
                                ),
                              ],
                              onSelected: (action) async {
                                if (action == 'earlier') {
                                  await _extendSlotHistory(
                                    context,
                                    data,
                                    term,
                                    slot,
                                  );
                                  return;
                                }
                                if (action == 'retire') {
                                  if (await confirm(
                                        context,
                                        'Retire weekly slot?',
                                        'Future unstarted, unmarked occurrences are removed. Past and marked records are kept. Add a replacement slot if the timetable changed.',
                                        action: 'Retire',
                                      ) &&
                                      context.mounted) {
                                    await mutate(
                                      context,
                                      ref,
                                      (repo) => repo.retireSlot(
                                        slot.id,
                                        DateTime.now(),
                                      ),
                                    );
                                  }
                                }
                              },
                            ),
                          ),
                        ),
                    ],
                ],
              ),
              if (data.patterns.any(
                (s) =>
                    !s.active &&
                    (subjectId == null || s.subjectId == subjectId),
              ))
                ExpansionTile(
                  key: const PageStorageKey<String>(
                    'timetable-earlier-patterns',
                  ),
                  title: const Text('Earlier timetable patterns'),
                  children: [
                    for (final old in data.patterns.where(
                      (s) =>
                          !s.active &&
                          (subjectId == null || s.subjectId == subjectId),
                    ))
                      ListTile(
                        title: Text(
                          '${data.subjects.firstWhere((s) => s.id == old.subjectId).code} · ${weekdays[old.weekday - 1]} ${timeLabel(old.startMinute)}–${timeLabel(old.endMinute)}',
                        ),
                        subtitle: Text(
                          old.untilDay == null
                              ? 'Legacy retired pattern; exact retirement date unavailable'
                              : '${old.effectiveDay} to before ${old.untilDay}',
                        ),
                      ),
                  ],
                ),
              FilledButton.icon(
                onPressed: data.subjects.isEmpty
                    ? null
                    : () => _addSlot(context, ref, data, term),
                icon: const Icon(Icons.add),
                label: const Text('Add weekly class'),
              ),
              if (subjectId == null)
                OutlinedButton.icon(
                  onPressed: data.subjects.isEmpty
                      ? null
                      : () async {
                          final subject = await chooseSubject(
                            context,
                            data.subjects,
                          );
                          if (subject != null && context.mounted) {
                            await extraForm(context, ref, term, subject);
                          }
                        },
                  icon: const Icon(Icons.event_available),
                  label: const Text('Add extra lecture'),
                ),
              if (data.subjects.isEmpty)
                TextButton(
                  onPressed: () => context.push('/setup'),
                  child: const Text('Add subjects first'),
                ),
              if (subjectId == null) ...[
                ExpansionTile(
                  key: const PageStorageKey<String>(
                    'timetable-upcoming-extras',
                  ),
                  title: const Text('Upcoming extra classes'),
                  children: [
                    if (!data.lectures.any(
                      (l) =>
                          l.slotId == null &&
                          !hasStarted(l.day, l.startMinute, DateTime.now()),
                    ))
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('No upcoming extra classes.'),
                      ),
                    for (final extra in data.lectures.where(
                      (l) =>
                          l.slotId == null &&
                          !hasStarted(l.day, l.startMinute, DateTime.now()),
                    ))
                      Card(
                        child: ListTile(
                          title: Text(
                            data.subjects
                                .firstWhere((s) => s.id == extra.subjectId)
                                .name,
                          ),
                          subtitle: Text(
                            '${extra.day} · ${timeLabel(extra.startMinute)}–${timeLabel(extra.endMinute)}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Delete upcoming extra',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              if (await confirm(
                                    context,
                                    'Delete extra class?',
                                    'This removes the extra lecture from the forecast.',
                                    action: 'Delete',
                                  ) &&
                                  context.mounted) {
                                await mutate(
                                  context,
                                  ref,
                                  (repo) => repo.deleteExtra(extra.id),
                                );
                              }
                            },
                          ),
                        ),
                      ),
                  ],
                ),
                ExpansionTile(
                  key: const PageStorageKey<String>('timetable-holidays'),
                  title: const Text('Holidays & special days'),
                  subtitle: Text('${data.holidays.length} dates'),
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Holiday dates suppress recurring lectures, not manually added extra lectures.',
                      ),
                    ),
                    for (final holiday in data.holidays)
                      Card(
                        child: ListTile(
                          title: Text(holiday.label),
                          subtitle: Text(holiday.day),
                          trailing: IconButton(
                            tooltip: 'Remove holiday',
                            icon: const Icon(Icons.close),
                            onPressed: () async {
                              if (await confirm(
                                    context,
                                    'Remove holiday?',
                                    'Unmarked weekly classes may be generated again.',
                                    action: 'Remove',
                                  ) &&
                                  context.mounted) {
                                await mutate(
                                  context,
                                  ref,
                                  (repo) => repo.removeHoliday(holiday.id),
                                );
                              }
                            },
                          ),
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _holiday(context, ref, term),
                      icon: const Icon(Icons.add),
                      label: const Text('Add holiday'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await askFields(
                          context,
                          'Special working day',
                          [
                            FieldSpec(
                              'day',
                              'Date',
                              initial: dayKey(addDay(DateTime.now())),
                              kind: 'date',
                            ),
                            const FieldSpec(
                              'weekday',
                              'Follow timetable for',
                              initial: '1',
                              kind: 'weekday',
                            ),
                          ],
                          note:
                              'Replaces recurring classes on one future date with explicit extra classes. To undo, delete those extras and remove the special-day holiday.',
                          submit: saveFields(
                            context,
                            (repo, values) => repo.specialDay(
                              term,
                              values['day']!,
                              int.parse(values['weekday']!),
                              DateTime.now(),
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.event_repeat),
                      label: const Text('Special working day'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      }),
    ),
  );
}
