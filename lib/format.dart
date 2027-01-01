// Sizes, speeds and times as people read them. Decimal units, as the design.

const mb = 1000000;

String size(num bytes) {
  if (bytes >= 1e9) {
    return '${(bytes / 1e9).toStringAsFixed(bytes < 1e10 ? 1 : 0)} GB';
  }
  if (bytes >= 1e7) return '${(bytes / mb).round()} MB';
  if (bytes >= 1e5) return '${(bytes / mb).toStringAsFixed(1)} MB';
  if (bytes <= 0) return '0 KB';
  final kb = (bytes / 1000).round();
  return '${kb < 1 ? 1 : kb} KB';
}

/// The number alone; [unit] names it.
String rate(num bytesPerSecond, {required bool bits}) {
  if (bits) return '${(bytesPerSecond * 8 / mb).round()}';
  final v = bytesPerSecond / mb;
  return v <= 0 || v >= 10 ? '${v.round()}' : v.toStringAsFixed(1);
}

String unit({required bool bits}) => bits ? 'Mbps' : 'MB/s';

String clock(num seconds) {
  if (!seconds.isFinite) return '–';
  if (seconds < 1) return 'under 1 s';
  if (seconds < 60) return '${seconds.ceil()} s';
  final s = seconds.round();
  if (s < 3600) return '${s ~/ 60} min ${s % 60} s';
  return '${s ~/ 3600} h ${(s % 3600) ~/ 60} min';
}

String count(int n, [String word = 'item']) => '$n $word${n == 1 ? '' : 's'}';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "Today", "Yesterday" or "29 Dec 2026".
String day(DateTime when, [DateTime? now]) {
  final today = now ?? DateTime.now();
  // In UTC, so a clock change cannot make a day 23 hours long.
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(when.year, when.month, when.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  final year = when.year == today.year ? '' : ' ${when.year}';
  return '${when.day} ${_months[when.month - 1]}$year';
}

String time(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
