import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'appearance.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/backup.dart';
import '../core/calendar.dart';
import '../core/database.dart';
import '../core/platform.dart';
import '../core/providers.dart';
import '../core/repository.dart';
import 'forms.dart';
import 'feedback.dart';

Widget loadProduct(WidgetRef ref, Widget Function(SemesterSnapshot) build) =>
    ref
        .watch(snapshotProvider)
        .when(
          data: build,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(snapshotProvider),
              child: Text('Retry: $error'),
            ),
          ),
        );

class ProductNav extends StatelessWidget {
  const ProductNav({super.key, required this.index});
  final int index;
  @override
  Widget build(BuildContext context) => NavigationBar(
    height: 68,
    selectedIndex: index,
    onDestinationSelected: (i) =>
        context.go(['/', '/subjects', '/timetable'][i]),
    destinations: const [
      NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home_rounded),
        label: 'Home',
      ),
      NavigationDestination(
        icon: Icon(Icons.layers_outlined),
        selectedIcon: Icon(Icons.layers_rounded),
        label: 'Subjects',
      ),
      NavigationDestination(
        icon: Icon(Icons.calendar_month_outlined),
        selectedIcon: Icon(Icons.calendar_month_rounded),
        label: 'Timetable',
      ),
    ],
  );
}

class QuickAttendance extends ConsumerWidget {
  const QuickAttendance({super.key, required this.lecture, required this.now});
  final DateTime now;
  final LectureRow lecture;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final actions = [
      if (hasStarted(lecture.day, lecture.startMinute, now)) ...[
        ('present', 'Present', scheme.primary),
        ('absent', 'Absent', scheme.error),
      ],
      if (lecture.day.compareTo(dayKey(now)) <= 0)
        ('cancelled', 'Cancelled', scheme.onSurfaceVariant),
    ];
    if (actions.isEmpty) {
      return const SizedBox.shrink();
    }
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final action in actions)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: action.$3,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              minimumSize: const Size(0, 44),
              side: BorderSide(color: scheme.outlineVariant),
            ),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final container = ProviderScope.containerOf(
                context,
                listen: false,
              );
              Object? token;
              final ok = await mutate(context, ref, (repo) async {
                token = await repo.correctSelected(
                  {lecture.id: lecture.status},
                  action.$1,
                  DateTime.now(),
                );
              });
              if (ok && messenger.mounted && token != null) {
                HapticFeedback.selectionClick();
                showAttendanceFeedback(
                  messenger,
                  '${action.$2} saved',
                  undo: () async {
                    try {
                      await container
                          .read(repositoryProvider)
                          .undoCorrection(token!);
                      container.invalidate(snapshotProvider);
                    } catch (e) {
                      showAttendanceFeedback(messenger, 'Undo failed: $e');
                    }
                  },
                );
              }
            },
            child: Text(action.$2),
          ),
      ],
    );
  }
}

Future<void> _bulkFeedback(
  BuildContext context,
  WidgetRef ref,
  Future<List<int>> Function(AttendanceRepository) work,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  var changed = <int>[];
  final ok = await mutate(context, ref, (repo) async {
    changed = await work(repo);
  });
  if (!ok || !messenger.mounted || changed.isEmpty) {
    return;
  }
  HapticFeedback.selectionClick();
  showAttendanceFeedback(
    messenger,
    '${changed.length} classes marked present',
    undo: () async {
      try {
        await container.read(repositoryProvider).undoBulk(changed);
        container.invalidate(snapshotProvider);
      } catch (e) {
        showAttendanceFeedback(messenger, 'Undo failed: $e');
      }
    },
  );
}

Future<void> markRemaining(
  BuildContext context,
  WidgetRef ref,
  List<LectureRow> rows, {
  required List<LectureRow> allToday,
}) async {
  final now = DateTime.now();
  final needsConfirmation = allToday.any(
    (r) => r.status != 'cancelled' && !hasEnded(r.day, r.endMinute, now),
  );
  if (needsConfirmation) {
    if (!await confirm(
          context,
          'Full attendance today? 👀',
          'Pakka saari remaining classes jaoge? No surprise bunks? 😂',
          action: 'Pakka! 😎',
        ) ||
        !context.mounted) {
      return;
    }
  }
  final ids = rows.map((r) => r.id).toList();
  await _bulkFeedback(
    context,
    ref,
    (repo) => repo.markRemainingPresent(
      ids,
      DateTime.now(),
      allowAdvance: needsConfirmation,
    ),
  );
}

Future<void> markPrevious(
  BuildContext context,
  WidgetRef ref,
  List<LectureRow> rows,
) async {
  if (rows.isEmpty) {
    return;
  }
  if (!await confirm(
        context,
        'Mark ${rows.length} previous classes present?',
        'Mark any absences and cancellations first. Only the selected unmarked classes from previous days will change. Today and already marked records are unchanged.',
        action: 'Mark present',
      ) ||
      !context.mounted) {
    return;
  }
  final ids = rows.map((r) => r.id).toList();
  await _bulkFeedback(
    context,
    ref,
    (repo) => repo.markPreviousPresent(ids, DateTime.now()),
  );
}

Future<void> baselineForm(
  BuildContext context,
  WidgetRef ref,
  SemesterSnapshot data,
  SubjectRow subject,
) async {
  final pref = data.preferences[subject.id];
  final term = data.term!;
  final today = dayKey(DateTime.now());
  final defaultDay = today.compareTo(term.endDay) > 0
      ? term.endDay
      : today.compareTo(term.startDay) < 0
      ? term.startDay
      : today;
  final values = await askFields(
    context,
    'Earlier attendance · ${subject.code}',
    [
      FieldSpec(
        'cutoff',
        'First day to track individually',
        initial: pref?.cutoff.isNotEmpty == true ? pref!.cutoff : defaultDay,
        kind: 'date',
      ),
      FieldSpec(
        'present',
        'Earlier classes attended',
        initial: pref?.historyKnown == false
            ? ''
            : '${pref?.priorPresent ?? 0}',
        optional: true,
        kind: 'count',
      ),
      FieldSpec(
        'absent',
        'Earlier classes missed',
        initial: pref?.historyKnown == false ? '' : '${pref?.priorAbsent ?? 0}',
        optional: true,
        kind: 'count',
      ),
    ],
    note:
        'Enter totals strictly BEFORE the tracking date. Leave both counts blank if unknown; advice will remain unavailable until corrected. Earlier unmarked recurring classes are replaced by these totals. Existing marked or extra classes are never removed by this operation. The tracking date is then locked.',
  );
  if (values == null || !context.mounted) {
    return;
  }
  final present = values['present']!, absent = values['absent']!;
  if (present.isEmpty != absent.isEmpty) {
    showAttendanceFeedback(
      ScaffoldMessenger.of(context),
      'Enter both counts or leave both blank.',
    );
    return;
  }
  await mutate(
    context,
    ref,
    (repo) => repo.setBaseline(
      subject.id,
      values['cutoff']!,
      int.tryParse(present) ?? 0,
      int.tryParse(absent) ?? 0,
      present.isNotEmpty,
      DateTime.now(),
    ),
  );
}

class DataSettingsScreen extends ConsumerStatefulWidget {
  const DataSettingsScreen({super.key});
  @override
  ConsumerState<DataSettingsScreen> createState() => _DataSettingsState();
}

class _DataSettingsState extends ConsumerState<DataSettingsScreen> {
  ReminderOptions? _options;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _readReminder();
  }

  Future<void> _readReminder() async {
    try {
      final value = await AttendXPlatform.reminderOptions();
      if (mounted) {
        setState(() => _options = value);
      }
    } catch (_) {
      /* Android-only settings. */
    }
  }

  Future<void> _operation(Future<void> Function() work) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await work();
    } catch (e) {
      if (mounted) {
        showAttendanceFeedback(ScaffoldMessenger.of(context), '$e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _change(ReminderOptions options) => _operation(() async {
    final ok = await AttendXPlatform.setReminderOptions(options);
    if (!mounted) {
      return;
    }
    if (ok) {
      setState(() => _options = options);
      ref.invalidate(snapshotProvider);
    } else {
      showAttendanceFeedback(
        ScaffoldMessenger.of(context),
        'Allow notifications in Android settings to enable reminders.',
      );
    }
  });
  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(
      label,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final options = _options;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: loadProduct(
          ref,
          (data) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              _heading('Academic'),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.school_outlined),
                  title: const Text('Semester & subjects'),
                  subtitle: Text(data.term?.title ?? 'Set up your semester'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/setup'),
                ),
              ),
              _heading('Appearance'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: ValueListenableBuilder<ThemeMode>(
                    valueListenable: appThemeMode,
                    builder: (context, mode, _) => DropdownButton<ThemeMode>(
                      isExpanded: true,
                      value: mode,
                      items: const [
                        DropdownMenuItem(
                          value: ThemeMode.system,
                          child: Text('System default'),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.light,
                          child: Text('Light'),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.dark,
                          child: Text('Dark'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setAppearance(value);
                        }
                      },
                    ),
                  ),
                ),
              ),
              _heading('Notifications'),
              if (options == null)
                Card(
                  child: ListTile(
                    title: const Text('Notification settings unavailable'),
                    subtitle: const Text('Available on Android.'),
                    trailing: IconButton(
                      onPressed: _readReminder,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Retry',
                    ),
                  ),
                )
              else
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: const Text('Upcoming class'),
                        subtitle: const Text(
                          'Time, room and last recorded bunk advice',
                        ),
                        value: options.enabled(1),
                        onChanged: _busy
                            ? null
                            : (value) => _change(options.toggle(1, value)),
                      ),
                      if (options.enabled(1))
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: DropdownButtonFormField<int>(
                            initialValue: options.lead,
                            decoration: const InputDecoration(
                              labelText: 'Remind me before class',
                            ),
                            items: [
                              for (final minute in [5, 10, 15, 30])
                                DropdownMenuItem(
                                  value: minute,
                                  child: Text('$minute minutes'),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (value) {
                                    if (value != null) {
                                      _change(options.withLead(value));
                                    }
                                  },
                          ),
                        ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: const Text('Daily attendance'),
                        subtitle: const Text(
                          'After the last class, if unmarked',
                        ),
                        value: options.enabled(2),
                        onChanged: _busy
                            ? null
                            : (value) => _change(options.toggle(2, value)),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: const Text('Attendance warnings'),
                        subtitle: const Text(
                          'Low attendance and recovery risk',
                        ),
                        value: options.enabled(4),
                        onChanged: _busy
                            ? null
                            : (value) => _change(options.toggle(4, value)),
                      ),
                    ],
                  ),
                ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Text(
                  'Android may delay reminders. Advice uses the last saved attendance. Reopen AttendX after changing your phone clock.',
                ),
              ),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _operation(() async {
                        final ok = await AttendXPlatform.testNotification();
                        if (mounted) {
                          showAttendanceFeedback(
                            ScaffoldMessenger.of(this.context),
                            ok
                                ? 'Test notification sent.'
                                : 'Enable notifications in Android settings, then retry.',
                          );
                        }
                      }),
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Send test notification'),
              ),
              _heading('Your data'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      enabled: !_busy,
                      leading: const Icon(Icons.save_alt),
                      title: const Text('Export backup'),
                      subtitle: const Text('Save all attendance and semesters'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _busy
                          ? null
                          : () => _operation(() async {
                              final backup = await BackupData.export(
                                ref.read(databaseProvider),
                              );
                              final saved = await AttendXPlatform.saveFile(
                                'AttendX-backup-${dayKey(DateTime.now())}.json',
                                backup,
                              );
                              if (saved && mounted) {
                                showAttendanceFeedback(
                                  ScaffoldMessenger.of(this.context),
                                  'Backup saved.',
                                );
                              }
                            }),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      enabled: !_busy,
                      leading: const Icon(Icons.restore),
                      title: const Text('Restore backup'),
                      subtitle: const Text('Replace data from a saved file'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _busy
                          ? null
                          : () => _operation(() async {
                              final raw = await AttendXPlatform.openFile();
                              if (raw == null || !mounted) {
                                return;
                              }
                              final backup = BackupData.parse(raw);
                              if (await confirm(
                                    this.context,
                                    'Replace all local data?',
                                    '${backup.terms.length} semester(s), ${backup.subjects.length} subjects and ${backup.lectures.length} lectures will be restored. All current records will be replaced. Export a backup first.',
                                    action: 'Replace',
                                  ) &&
                                  mounted) {
                                await mutate(this.context, ref, (repo) async {
                                  await backup.restore(repo.db);
                                  repo.clearUndo();
                                });
                              }
                            }),
                    ),
                  ],
                ),
              ),
              _heading('About'),
              const Card(
                child: ListTile(
                  leading: Icon(Icons.privacy_tip_outlined),
                  title: Text('AttendX · 1.5'),
                  subtitle: Text(
                    'Offline-first. No account or cloud attendance storage. Keep a backup before uninstalling.',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
