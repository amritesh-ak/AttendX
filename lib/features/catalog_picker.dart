import 'package:flutter/material.dart';
import '../core/catalog.dart';
import '../core/download.dart';
import '../core/import_data.dart';

/// Fetches public academic data only. Nothing is saved until the existing
/// timetable preview is confirmed and imported into the local database.
class CampusCatalogScreen extends StatefulWidget {
  const CampusCatalogScreen({super.key, this.download = downloadTimetable});
  final Future<String> Function(String) download;

  @override
  State<CampusCatalogScreen> createState() => _CampusCatalogScreenState();
}

class _CampusCatalogScreenState extends State<CampusCatalogScreen> {
  List<CatalogEntry>? _entries;
  String? _department;
  int? _year;
  CatalogEntry? _selected;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
      _entries = null;
      _department = null;
      _year = null;
      _selected = null;
    });
    try {
      final entries = parseCatalog(await widget.download(campusCatalogUrl));
      if (!mounted) {
        return;
      }
      setState(() => _entries = entries);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(
        () => _error =
            'Could not load the campus catalog. Check your internet connection or try again later.',
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  List<CatalogEntry> get _matching => (_entries ?? const <CatalogEntry>[])
      .where(
        (entry) => entry.branch == _department && entry.academicYear == _year,
      )
      .toList();

  Future<void> _fetch() async {
    final entry = _selected;
    if (entry == null || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final input = TimetableImport.parse(
        stripJsonBom(await widget.download(entry.url)),
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(input);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(
        () => _error =
            'Could not open this timetable. Try again or use manual setup.',
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _choice<T>(
    String label,
    T? value,
    List<T> values,
    String Function(T) text,
    ValueChanged<T?> change,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          InputDecorator(
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                isExpanded: true,
                value: value,
                hint: Text('Select $label'),
                items: [
                  for (final item in values)
                    DropdownMenuItem<T>(
                      value: item,
                      child: Text(text(item), overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _busy || values.isEmpty ? null : change,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    final departments =
        (entries ?? const <CatalogEntry>[])
            .map((entry) => entry.branch)
            .toSet()
            .toList()
          ..sort();
    final years =
        (entries ?? const <CatalogEntry>[])
            .where((entry) => entry.branch == _department)
            .map((entry) => entry.academicYear)
            .toSet()
            .toList()
          ..sort();
    final matches = _matching;
    return Scaffold(
      appBar: AppBar(title: const Text('Campus timetable')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Find your classes',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Choose your department and year. Review courses before saving them to your device.',
            ),
            const SizedBox(height: 20),
            if (_busy) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 12),
              Text(
                entries == null ? 'Loading catalog…' : 'Downloading timetable…',
              ),
              const SizedBox(height: 16),
            ],
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : entries == null
                    ? _load
                    : _fetch,
                child: const Text('Retry'),
              ),
              const SizedBox(height: 16),
            ],
            if (entries != null && entries.isEmpty) ...[
              const Text('No campus timetables have been published yet.'),
              OutlinedButton(
                onPressed: _busy ? null : _load,
                child: const Text('Refresh catalog'),
              ),
            ],
            if (entries != null && entries.isNotEmpty) ...[
              _choice<String>(
                'department',
                _department,
                departments,
                (value) => value,
                (value) => setState(() {
                  _department = value;
                  _year = null;
                  _selected = null;
                  _error = null;
                }),
              ),
              _choice<int>(
                'academic year',
                _year,
                years,
                (value) => 'Year $value',
                (value) => setState(() {
                  _year = value;
                  _selected = _matching.length == 1 ? _matching.single : null;
                  _error = null;
                }),
              ),
              if (matches.length > 1)
                _choice<CatalogEntry>(
                  'semester / section',
                  _selected,
                  matches,
                  (entry) =>
                      'Semester ${entry.semester}${entry.section.isEmpty ? '' : ' · ${entry.section}'}',
                  (value) => setState(() {
                    _selected = value;
                    _error = null;
                  }),
                ),
              if (_selected != null) Text(_selected!.label),
              if (_selected != null &&
                  _selected!.label.toUpperCase().contains('TEST ONLY'))
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Test data only — not an official IIT (BHU) timetable.',
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy || _selected == null ? null : _fetch,
                child: const Text('Review timetable'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : _load,
                child: const Text('Refresh catalog'),
              ),
            ],
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to manual setup'),
            ),
          ],
        ),
      ),
    );
  }
}
