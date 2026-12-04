import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../homework/school_date.dart';
import 'circular.dart';

final _rome = _schoolTimeZone();

tz.Location _schoolTimeZone() {
  tz_data.initializeTimeZones();
  return tz.getLocation('Europe/Rome');
}

SchoolDate circularSchoolDay(DateTime instant) {
  final date = tz.TZDateTime.from(instant, _rome);
  return SchoolDate(date.year, date.month, date.day);
}

bool isExpiredCircular(Circular circular, SchoolDate today) {
  final boundary = DateTime.utc(today.year, today.month, today.day);
  bool isPast(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day).isBefore(boundary);

  var hasCertainDate = false;
  for (final event in circular.events) {
    final start = event.startsAt;
    if (event.needsReview || event.cancelled || start == null) continue;
    hasCertainDate = true;
    final end = event.endsAt;
    if (!isPast(start) || (end != null && !isPast(end))) return false;
  }
  return hasCertainDate;
}
