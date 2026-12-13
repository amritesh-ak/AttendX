import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/calendar.dart';
import '../core/database.dart';
import '../core/providers.dart';
import '../core/repository.dart';
import 'forms.dart';

/// These are timetable dates, not evidence that a lecture took place.
Map<String, int> earlierScheduledDates(
  SemesterSnapshot data,
  SubjectRow subject,
  String cutoff,
) {
  final term = data.term;
  if (term == null || cutoff.isEmpty) {
    return {};
  }
  final excluded = data.holidays.map((h) => h.day).toSet();
  final slots = data.patterns.where((s) => s.subjectId == subject.id).toList();
  final result = <String, int>{};
  for (
    var d = parseDay(term.startDay);
    dayKey(d).compareTo(cutoff) < 0 && dayKey(d).compareTo(term.endDay) <= 0;
    d = addDay(d)
  ) {
    final day = dayKey(d);
    if (excluded.contains(day) || !subjectApplies(subject, day)) {
      continue;
    }
    final count = slots
        .where((s) => s.weekday == d.weekday && slotApplies(s, day))
        .length;
    if (count > 0) {
      result[day] = count;
    }
  }
  return result;
}

class EarlierTotalsPanel extends ConsumerStatefulWidget {
  const EarlierTotalsPanel({
    super.key,
    required this.data,
    required this.subject,
    required this.now,
  });
  final SemesterSnapshot data;
  final SubjectRow subject;
  final DateTime now;
  @override
  ConsumerState<EarlierTotalsPanel> createState() => _EarlierTotalsPanelState();
}

class _EarlierTotalsPanelState extends ConsumerState<EarlierTotalsPanel> {
  late final _pref = widget.data.preferences[widget.subject.id];
  late final _locked = _pref?.cutoff.isNotEmpty == true;
  late final _present = TextEditingController(
    text: _locked && (_pref?.historyKnown ?? false)
        ? '${_pref?.priorPresent ?? 0}'
        : '',
  );
  late final _absent = TextEditingController(
    text: _locked && (_pref?.historyKnown ?? false)
        ? '${_pref?.priorAbsent ?? 0}'
        : '',
  );
  late final _last = dayKey(widget.now).compareTo(widget.data.term!.endDay) > 0
      ? widget.data.term!.endDay
      : dayKey(widget.now);
  late String _cutoff = _locked ? _pref!.cutoff : _last;
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _present.dispose();
    _absent.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDay(_cutoff),
      firstDate: parseDay(widget.data.term!.startDay),
      lastDate: parseDay(_last),
    );
    if (mounted && picked != null) {
      setState(() {
        _cutoff = dayKey(picked);
        _error = null;
      });
    }
  }

  Future<void> _save() async {
    if (_busy) {
      return;
    }
    final p = int.tryParse(_present.text.trim());
    final a = int.tryParse(_absent.text.trim());
    if (p == null || a == null || p < 0 || a < 0 || p + a > 10000) {
      setState(
        () => _error =
            'Enter both exact totals (0 is allowed; maximum combined total 10000).',
      );
      return;
    }
    if (!_locked &&
        !await confirm(
          context,
          'Use earlier totals?',
          'Unmarked recurring classes before $_cutoff will be replaced by these totals. Individual dates will not be marked Present or Absent. Already recorded or extra classes cannot be replaced.',
          action: 'Save totals',
        )) {
      return;
    }
    if (!mounted || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(repositoryProvider)
          .setBaseline(widget.subject.id, _cutoff, p, a, true, DateTime.now());
      if (!mounted) {
        return;
      }
      ref.invalidate(snapshotProvider);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Earlier totals saved')));
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is FormatException
              ? e.message
              : 'Could not save totals. Try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final term = widget.data.term!;
    final colors = Theme.of(context).colorScheme;
    if (_last.compareTo(term.startDay) <= 0) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('No earlier semester dates yet.'),
        ),
      );
    }
    final covered = widget.data
        .forSubject(widget.subject.id)
        .where((l) => l.day.compareTo(_cutoff) < 0)
        .toList();
    final protected = covered.any(
      (l) => l.status != 'pending' || l.slotId == null,
    );
    final count = earlierScheduledDates(
      widget.data,
      widget.subject,
      _cutoff,
    ).values.fold(0, (a, b) => a + b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter earlier totals',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            const Text(
              'Use this if you know the total attended and missed, but not the exact dates.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _locked || _busy ? null : _pickDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text('Before $_cutoff${_locked ? ' (locked)' : ''}'),
            ),
            Text(
              '$count scheduled classes in this period based on the available timetable. This is not a confirmed conducted count.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (protected)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Recorded or extra classes exist in this period. Choose an earlier cutoff or correct those records by date.',
                  style: TextStyle(color: colors.error),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _present,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Attended',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _absent,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Missed',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!, style: TextStyle(color: colors.error)),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy || protected || _cutoff == term.startDay
                    ? null
                    : _save,
                child: Text(_busy ? 'Saving...' : 'Save earlier totals'),
              ),
            ),
            const Text(
              'Totals do not create dated Present or Absent entries. Classes on and after the cutoff remain editable individually.',
            ),
          ],
        ),
      ),
    );
  }
}
