String listingAge(DateTime createdAt, {DateTime? now}) {
  final current = (now ?? DateTime.now()).toUtc();
  final posted = createdAt.toUtc();
  final age = current.difference(posted);
  if (age.inMinutes < 1) return 'Just now';
  String ago(int n, String unit) => '$n $unit${n == 1 ? '' : 's'} ago';
  if (age.inHours < 1) return ago(age.inMinutes, 'minute');
  if (age.inDays < 1) return ago(age.inHours, 'hour');
  var months = (current.year - posted.year) * 12 + current.month - posted.month;
  if (current.day < posted.day ||
      (current.day == posted.day && current.hour < posted.hour)) {
    months--;
  }
  if (months < 1) return ago(age.inDays, 'day');
  if (months < 12) return ago(months, 'month');
  return ago(months ~/ 12, 'year');
}
