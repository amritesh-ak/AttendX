import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/calendar.dart';
import '../core/database.dart';
import '../core/providers.dart';
import '../core/repository.dart';
import 'feedback.dart';

class FieldSpec {
  const FieldSpec(
    this.key,
    this.label, {
    this.initial = '',
    this.optional = false,
    this.kind = 'text',
    this.hint,
    this.lines = 1,
  });
  final String key, label, initial, kind;
  final String? hint;
  final bool optional;
  final int lines;
}

Future<Map<String, String>?> askFields(
  BuildContext context,
  String title,
  List<FieldSpec> fields, {
  String? note,
  String button = 'Save',
}) => showDialog<Map<String, String>>(
  context: context,
  builder: (_) =>
      _FieldsDialog(title: title, fields: fields, note: note, button: button),
);

class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog({
    required this.title,
    required this.fields,
    required this.button,
    this.note,
  });
  final String title, button;
  final String? note;
  final List<FieldSpec> fields;
  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  final _key = GlobalKey<FormState>();
  late final _controllers = {
    for (final f in widget.fields)
      f.key: TextEditingController(text: f.initial),
  };
  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(FieldSpec f) async {
    final c = _controllers[f.key]!;
    if (f.kind == 'date') {
      final first = DateTime(2000);
      final last = DateTime(2100, 12, 31);
      final parsed = DateTime.tryParse(c.text) ?? DateTime.now();
      final initial = parsed.isBefore(first)
          ? first
          : parsed.isAfter(last)
          ? last
          : parsed;
      final selected = await showDatePicker(
        context: context,
        firstDate: first,
        lastDate: last,
        initialDate: initial,
      );
      if (mounted && selected != null) {
        c.text = dayKey(selected);
      }
    } else {
      final initial = (() {
        try {
          final m = parseTime(c.text);
          return TimeOfDay(hour: m ~/ 60, minute: m % 60);
        } catch (_) {
          return const TimeOfDay(hour: 9, minute: 0);
        }
      })();
      final selected = await showTimePicker(
        context: context,
        initialTime: initial,
      );
      if (mounted && selected != null) {
        c.text = timeLabel(selected.hour * 60 + selected.minute);
      }
    }
  }

  String? _validate(FieldSpec f, String? input) {
    final value = input?.trim() ?? '';
    if (value.isEmpty) {
      return f.optional ? null : 'Required';
    }
    try {
      switch (f.kind) {
        case 'status':
          if (!['pending', 'present', 'absent'].contains(value)) {
            return 'Choose attendance';
          }
          break;
        case 'date':
          parseDay(value);
          break;
        case 'time':
          parseTime(value);
          break;
        case 'count':
          final count = int.tryParse(value);
          if (count == null || count < 0 || count > 10000) {
            return 'Enter 0–10000';
          }
          break;
        case 'threshold':
          final n = int.tryParse(value);
          if (n == null || n < 1 || n > 100) {
            return 'Enter 1–100';
          }
          break;
        case 'weekday':
          final n = int.tryParse(value);
          if (n == null || n < 1 || n > 7) {
            return 'Enter 1–7';
          }
          break;
      }
    } on FormatException catch (e) {
      return e.message;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: _key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.note != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(widget.note!),
                ),
              for (final f in widget.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: f.kind == 'weekday' || f.kind == 'status'
                      ? DropdownButtonFormField<String>(
                          initialValue: _controllers[f.key]!.text,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: f.label),
                          items: [
                            if (f.kind == 'weekday')
                              for (var i = 0; i < weekdays.length; i++)
                                DropdownMenuItem(
                                  value: '${i + 1}',
                                  child: Text(weekdays[i]),
                                )
                            else ...const [
                              DropdownMenuItem(
                                value: 'pending',
                                child: Text('Unmarked'),
                              ),
                              DropdownMenuItem(
                                value: 'present',
                                child: Text('Present'),
                              ),
                              DropdownMenuItem(
                                value: 'absent',
                                child: Text('Absent'),
                              ),
                            ],
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              _controllers[f.key]!.text = value;
                            }
                          },
                          validator: (value) => _validate(f, value),
                        )
                      : TextFormField(
                          controller: _controllers[f.key],
                          maxLines: f.lines,
                          keyboardType:
                              f.kind == 'threshold' ||
                                  f.kind == 'weekday' ||
                                  f.kind == 'count'
                              ? TextInputType.number
                              : f.lines > 1
                              ? TextInputType.multiline
                              : TextInputType.text,
                          decoration: InputDecoration(
                            border: const OutlineInputBorder(),
                            labelText: f.label,
                            hintText: f.hint,
                            suffixIcon: f.kind == 'date' || f.kind == 'time'
                                ? IconButton(
                                    onPressed: () => _pick(f),
                                    icon: Icon(
                                      f.kind == 'date'
                                          ? Icons.calendar_today
                                          : Icons.schedule,
                                    ),
                                  )
                                : null,
                          ),
                          validator: (value) => _validate(f, value),
                        ),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_key.currentState!.validate()) {
            Navigator.pop(context, {
              for (final e in _controllers.entries) e.key: e.value.text.trim(),
            });
          }
        },
        child: Text(widget.button),
      ),
    ],
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message, {
  String action = 'Confirm',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

final _mutationBusy = Expando<bool>();

/// All mutations invalidate the active snapshot only after the database write.
/// A modal progress route prevents accidental duplicate submissions.
Future<bool> mutate(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function(AttendanceRepository) work,
) async {
  if (!context.mounted) {
    return false;
  }
  final container = ProviderScope.containerOf(context, listen: false);
  final repo = ref.read(repositoryProvider);
  if (_mutationBusy[repo] == true) {
    return false;
  }
  _mutationBusy[repo] = true;
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(),
          ),
        ),
      ),
    ),
  );
  navigator.push(route);
  Object? error;
  try {
    await work(repo);
    container.invalidate(snapshotProvider);
  } catch (e, stack) {
    error = e;
    debugPrint('AttendX operation: $e\n$stack');
  } finally {
    _mutationBusy[repo] = false;
    if (navigator.mounted && route.isActive) {
      navigator.removeRoute(route);
    }
  }
  if (error != null && context.mounted) {
    showAttendanceFeedback(
      ScaffoldMessenger.of(context),
      error is FormatException ? error.message : 'Operation failed: $error',
    );
  }
  return error == null;
}

Future<void> subjectForm(
  BuildContext context,
  WidgetRef ref,
  TermRow term, {
  SubjectRow? subject,
}) async {
  final data = await askFields(
    context,
    subject == null ? 'Add subject' : 'Edit subject',
    [
      FieldSpec(
        'code',
        'Subject code',
        initial: subject?.code ?? '',
        hint: 'MN321; MN321-T for tutorial',
      ),
      FieldSpec('name', 'Subject name', initial: subject?.name ?? ''),
      FieldSpec(
        'threshold',
        'Attendance requirement (%)',
        initial: '${subject?.threshold ?? 75}',
        kind: 'threshold',
      ),
    ],
    note:
        'For a separate tutorial or practical, use a unique code such as MN321-T.',
  );
  if (data == null || !context.mounted) {
    return;
  }
  await mutate(
    context,
    ref,
    (repo) => repo.saveSubject(
      term.id,
      data['code']!,
      data['name']!,
      int.parse(data['threshold']!),
      id: subject?.id,
    ),
  );
}

Future<SubjectRow?> chooseSubject(
  BuildContext context,
  List<SubjectRow> subjects,
) => showDialog<SubjectRow>(
  context: context,
  builder: (_) => SimpleDialog(
    title: const Text('Choose subject'),
    children: [
      for (final s in subjects)
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, s),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('${s.code} · ${s.name}'),
          ),
        ),
    ],
  ),
);

Future<void> extraForm(
  BuildContext context,
  WidgetRef ref,
  TermRow term,
  SubjectRow subject,
) async {
  final today = dayKey(DateTime.now());
  final initial = today.compareTo(term.startDay) < 0
      ? term.startDay
      : today.compareTo(term.endDay) > 0
      ? term.endDay
      : today;
  final clock = DateTime.now();
  final minute = clock.hour * 60 + clock.minute;
  final end = minute < 60 ? 60 : minute;
  final data = await askFields(
    context,
    'Add lecture · ${subject.code}',
    [
      FieldSpec('day', 'Date', initial: initial, kind: 'date'),
      FieldSpec(
        'start',
        'Start time',
        initial: timeLabel(end - 60),
        kind: 'time',
      ),
      FieldSpec('end', 'End time', initial: timeLabel(end), kind: 'time'),
      const FieldSpec(
        'status',
        'Attendance',
        initial: 'pending',
        kind: 'status',
      ),
      const FieldSpec('room', 'Room (optional)', optional: true),
    ],
    note:
        'Use for extra classes or a lecture not covered by the weekly timetable.',
  );
  if (data == null || !context.mounted) {
    return;
  }
  await mutate(
    context,
    ref,
    (repo) => repo.addExtra(
      term,
      subject.id,
      data['day']!,
      parseTime(data['start']!),
      parseTime(data['end']!),
      data['room']!,
      status: data['status']!.toLowerCase(),
      now: DateTime.now(),
    ),
  );
}
