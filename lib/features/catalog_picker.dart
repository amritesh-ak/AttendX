import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import '../core/catalog.dart';
import '../core/download.dart';
import '../core/import_data.dart';
import '../core/platform.dart';

/// Fetches public academic data only. Nothing is saved until the existing
/// timetable preview is confirmed and imported into the local database.
class CampusCatalogScreen extends StatefulWidget {
  const CampusCatalogScreen({
    super.key,
    this.download = downloadTimetable,
    this.readCache = AttendXPlatform.readCatalogCache,
    this.writeCache = AttendXPlatform.writeCatalogCache,
    this.readCacheTime,
  });
  final Future<String> Function(String) download;
  final Future<String?> Function(String) readCache;
  final Future<void> Function(String, String) writeCache;
  final Future<int?> Function(String)? readCacheTime;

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
  bool _cached = false;
  DownloadCancellation? _request;
  DateTime? _lastOnline;
  DateTime? _cachedAt;

  @override
  void dispose() {
    _request?.cancel();
    super.dispose();
  }

  Future<T> _readValidated<T>(String url, T Function(String) parse) async {
    final request = DownloadCancellation();
    _request = request;
    try {
      final raw = identical(widget.download, downloadTimetable)
          ? await downloadJson(url, cancellation: request)
          : await widget.download(url);
      request.check();
      final value = parse(raw);
      // A slow or unavailable cache must not block a successful online load.
      try {
        await widget.writeCache(url, raw).timeout(const Duration(seconds: 2));
      } catch (_) {
        /* Cache is best-effort. */
      }
      request.check();
      if (mounted) {
        setState(() => _lastOnline = DateTime.now());
      }
      return value;
    } catch (_) {
      request.check();
      String? saved;
      try {
        saved = await widget.readCache(url).timeout(const Duration(seconds: 2));
      } catch (_) {
        /* No usable cache. */
      }
      request.check();
      if (saved == null) {
        rethrow;
      }
      final value = parse(saved);
      DateTime? cachedAt;
      final readTime =
          widget.readCacheTime ??
          (identical(widget.readCache, AttendXPlatform.readCatalogCache)
              ? AttendXPlatform.catalogCacheTime
              : null);
      if (readTime != null) {
        try {
          final stamp = await readTime(url).timeout(const Duration(seconds: 2));
          if (stamp != null && stamp > 0) {
            cachedAt = DateTime.fromMillisecondsSinceEpoch(stamp);
          }
        } catch (_) {
          /* Old native build or unavailable metadata. */
        }
      }
      request.check();
      if (mounted) {
        setState(() {
          _cached = true;
          _cachedAt = cachedAt;
        });
      }
      return value;
    } finally {
      if (identical(_request, request)) {
        _request = null;
      }
    }
  }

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
      _cached = false;
      _cachedAt = null;
      _lastOnline = null;
      _department = null;
      _year = null;
      _selected = null;
    });
    try {
      final entries = await _readValidated(
        campusCatalogUrl,
        (raw) => parseCatalog(raw)
            .where(
              (e) =>
                  !kReleaseMode || !e.label.toUpperCase().contains('TEST ONLY'),
            )
            .toList(),
      );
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
      final input = await _readValidated(
        entry.url,
        (raw) => TimetableImport.parse(stripJsonBom(raw)),
      );
      if (!mounted) {
        return;
      }
      if (_cached) {
        // Loading has finished; do not keep animating behind the confirmation.
        setState(() => _busy = false);
        final proceed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('Using saved timetable'),
            content: const Text(
              'Some academic data came from an offline copy and may be outdated. Review before importing.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Review saved timetable'),
              ),
            ],
          ),
        );
        if (proceed != true || !mounted) {
          return;
        }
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
              TextButton(
                onPressed: () {
                  _request?.cancel();
                  Navigator.of(context).pop();
                },
                child: const Text('Cancel download'),
              ),
              const SizedBox(height: 16),
            ],
            if (_cached) const Text('Offline copy · may be outdated'),
            if (_cached && _cachedAt != null)
              Text(
                'Saved copy: ${_cachedAt!.toLocal().toString().substring(0, 16)}',
              ),
            if (!_cached && _lastOnline != null)
              Text(
                'Last online fetch: ${_lastOnline!.toLocal().toString().substring(0, 16)}',
              ),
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
