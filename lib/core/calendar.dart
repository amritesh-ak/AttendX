String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null || dayKey(parsed) != value || value.length != 10) {
    throw const FormatException('Use a valid date in YYYY-MM-DD format.');
  }
  return parsed;
}

DateTime addDay(DateTime d) => DateTime(d.year, d.month, d.day + 1);

int parseTime(String value) {
  final parts = value.split(':');
  if (parts.length != 2 ||
      !RegExp(r'^\d{1,2}$').hasMatch(parts[0]) ||
      parts[1].length != 2) {
    throw const FormatException('Use HH:mm (24-hour time).');
  }
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    throw const FormatException('Use a valid HH:mm time.');
  }
  return h * 60 + m;
}

String timeLabel(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

bool hasEnded(String day, int end, DateTime now) {
  final today = dayKey(now);
  return day.compareTo(today) < 0 ||
      (day == today && now.hour * 60 + now.minute >= end);
}

bool hasStarted(String day, int start, DateTime now) =>
    hasEnded(day, start, now);

void validateTerm(String start, String end) {
  final a = parseDay(start);
  final b = parseDay(end);
  if (b.isBefore(a) || b.difference(a).inDays > 366) {
    throw const FormatException('Semester must be 0–366 days long.');
  }
}

void validateSlot(int weekday, int start, int end) {
  if (weekday < 1 || weekday > 7 || start < 0 || end > 1439 || end <= start) {
    throw const FormatException(
      'Choose a valid weekday and end time after start time.',
    );
  }
}
