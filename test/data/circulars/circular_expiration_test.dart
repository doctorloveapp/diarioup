import 'package:diarioup/src/domain/circulars/circular.dart';
import 'package:diarioup/src/domain/circulars/circular_expiration.dart';
import 'package:diarioup/src/domain/homework/school_date.dart';
import 'package:flutter_test/flutter_test.dart';

CircularEvent event(
  DateTime? date, {
  DateTime? end,
  bool review = false,
  bool cancelled = false,
}) => CircularEvent(
  id: 'event',
  circularId: 'notice',
  description: 'Data operativa',
  evidence: '',
  topic: CircularTopic.payment,
  startsAt: date,
  endsAt: end,
  needsReview: review,
  cancelled: cancelled,
);

void main() {
  const today = SchoolDate(2027, 3, 29);
  final past = event(DateTime.utc(2027, 3, 28, 23, 59));
  final earlier = event(DateTime.utc(2027, 3, 26));
  final current = event(DateTime.utc(2027, 3, 29));
  final future = event(DateTime.utc(2027, 3, 30));
  final review = event(DateTime.utc(2027, 3, 31), review: true);
  final cancelled = event(DateTime.utc(2027, 3, 28), cancelled: true);

  bool expired(List<CircularEvent> events) => isExpiredCircular(
    Circular(id: 'notice', title: '', body: '', revision: 'r1', events: events),
    today,
  );

  test('data civile di Roma alla mezzanotte in ora legale e solare', () {
    expect(
      circularSchoolDay(DateTime.utc(2027, 3, 28, 21, 59)),
      const SchoolDate(2027, 3, 28),
    );
    expect(circularSchoolDay(DateTime.utc(2027, 3, 28, 22)), today);
    expect(
      circularSchoolDay(DateTime.utc(2027, 1, 15, 23)),
      const SchoolDate(2027, 1, 16),
    );
  });

  test(
    'solo le date certe interamente passate rendono scaduta la circolare',
    () {
      expect(expired([past, earlier]), isTrue);
      expect(expired([past, review]), isTrue);
      expect(expired([past, future]), isFalse);
      expect(expired([past, current]), isFalse);
      expect(expired([review, cancelled, event(null)]), isFalse);
      expect(expired([]), isFalse);
      expect(expired([event(past.startsAt, end: current.startsAt)]), isFalse);
      expect(expired([event(earlier.startsAt, end: past.startsAt)]), isTrue);
    },
  );
}
