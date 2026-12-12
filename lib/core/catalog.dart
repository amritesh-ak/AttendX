import 'dart:convert';

const campusCatalogUrl = String.fromEnvironment(
  'ATTENDX_CATALOG_URL',
  defaultValue:
      'https://raw.githubusercontent.com/amritesh-ak/AttendX/timetable/catalog.json',
);

String stripJsonBom(String raw) =>
    raw.startsWith('\uFEFF') ? raw.substring(1) : raw;

class CatalogEntry {
  const CatalogEntry(this.branch, this.semester, this.section, this.url);
  final String branch, semester, section, url;
  int get academicYear => (int.parse(semester) + 1) ~/ 2;
  String get label =>
      '$branch · Semester $semester${section.isEmpty ? '' : ' · $section'}';
}

List<CatalogEntry> parseCatalog(String raw) {
  if (raw.length > 500000) {
    throw const FormatException('Catalog is too large.');
  }
  final decoded = jsonDecode(stripJsonBom(raw));
  if (decoded is! Map<String, dynamic> ||
      decoded['version'] != 1 ||
      decoded['timetables'] is! List) {
    throw const FormatException(
      'Expected AttendX timetable catalog version 1.',
    );
  }
  final rows = decoded['timetables'] as List;
  if (rows.length > 500) {
    throw const FormatException('Catalog has too many entries.');
  }
  final entries = <CatalogEntry>[];
  final identities = <(String, int, String)>{};
  for (final row in rows) {
    if (row is! Map<String, dynamic>) {
      throw const FormatException('Invalid catalog entry.');
    }
    final branch = row['branch'],
        semester = row['semester'],
        section = row['section'] ?? '',
        url = row['url'];
    if (branch is! String ||
        branch.trim().isEmpty ||
        semester is! int ||
        semester < 1 ||
        semester > 12 ||
        section is! String ||
        url is! String) {
      throw const FormatException('Invalid catalog fields.');
    }
    final parsed = Uri.tryParse(url);
    if (parsed == null ||
        parsed.scheme != 'https' ||
        parsed.host.isEmpty ||
        parsed.userInfo.isNotEmpty) {
      throw const FormatException('Catalog timetable links must use HTTPS.');
    }
    if (!identities.add((branch.trim(), semester, section.trim()))) {
      throw const FormatException('Duplicate catalog entry.');
    }
    entries.add(
      CatalogEntry(
        branch.trim(),
        '$semester',
        section.trim(),
        parsed.toString(),
      ),
    );
  }
  return entries..sort((a, b) => a.label.compareTo(b.label));
}
