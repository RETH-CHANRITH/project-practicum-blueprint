/// Converts an ISO-8601 timestamp into a friendly relative label
/// such as `5 hours ago` or `3 days ago`. Returns `Recently` when unknown.
String timeAgo(String? iso) {
  if (iso == null || iso.isEmpty) return 'Recently';
  final date = DateTime.tryParse(iso);
  if (date == null) return 'Recently';

  final diff = DateTime.now().toUtc().difference(date.toUtc());
  if (diff.isNegative || diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) {
    final m = diff.inMinutes;
    return '$m ${m == 1 ? 'minute' : 'minutes'} ago';
  }
  if (diff.inHours < 24) {
    final h = diff.inHours;
    return '$h ${h == 1 ? 'hour' : 'hours'} ago';
  }
  if (diff.inDays < 7) {
    final d = diff.inDays;
    return '$d ${d == 1 ? 'day' : 'days'} ago';
  }
  if (diff.inDays < 30) {
    final w = diff.inDays ~/ 7;
    return '$w ${w == 1 ? 'week' : 'weeks'} ago';
  }
  final mo = diff.inDays ~/ 30;
  return '$mo ${mo == 1 ? 'month' : 'months'} ago';
}
