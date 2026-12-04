import 'package:diarioup/src/domain/circulars/circular.dart';
import 'package:diarioup/src/data/circulars/circular_analysis.dart';
import 'package:diarioup/src/data/circulars/circular_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;

const notice = Circular(
  id: 'board:synthetic',
  title: 'Comunicazione sintetica',
  body: '',
  revision: 'r1',
);
void main() {
  setUpAll(tzdata.initializeTimeZones);
  test(
    'argomenti italiani distinti e combinabili, senza categorie inventate',
    () {
      expect(classifyCircular('Uscita alle 12'), [CircularTopic.earlyExit]);
      expect(classifyCircular('Uscita didattica al museo'), [
        CircularTopic.trip,
      ]);
      expect(classifyCircular('Inizio delle lezioni alle 9'), [
        CircularTopic.lateEntry,
      ]);
      expect(classifyCircular('Tema: racconta le vacanze natalizie'), [
        CircularTopic.other,
      ]);
      expect(classifyCircular('Vacanze natalizie dal 23 dicembre 2026'), [
        CircularTopic.closure,
      ]);
      expect(
        classifyCircular('Viaggio di istruzione: versare quota entro gennaio'),
        containsAll([CircularTopic.trip, CircularTopic.payment]),
      );
      expect(classifyCircular('Informazione generale sulle attività'), [
        CircularTopic.other,
      ]);
    },
  );
  test(
    'date operative multiple, intervallo di chiusura e pubblicazione esclusa',
    () {
      final events = extractCircularEvents(
        circular: notice,
        text:
            'Pubblicato il 3 dicembre 2026\nPagamento quota entro 15 gennaio 2027; consegnare il modulo entro 18 gennaio 2027.\nScuola chiusa dal 23 dicembre 2026 al 6 gennaio 2027.',
      );
      expect(events.length, 3);
      expect(
        events.any((e) => e.startsAt == DateTime.utc(2026, 12, 3)),
        isFalse,
      );
      expect(
        events.where((e) => e.endsAt != null).single.endsAt,
        DateTime.utc(2027, 1, 6),
      );
      expect(events.every((e) => !e.needsReview), isTrue);
    },
  );
  test(
    'evidenza PDF, anno assente, OCR e classi diverse restano verificabili',
    () {
      final exact = extractCircularEvents(
        circular: notice,
        text: 'Versare quota entro il 15 gennaio 2027.',
        attachmentId: 'pdf',
        page: 2,
      );
      expect(exact.single.page, 2);
      expect(exact.single.startsAt, DateTime.utc(2027, 1, 15));
      expect(
        extractCircularEvents(
          circular: notice,
          text: 'Versare quota entro 15 gennaio',
        ).single.needsReview,
        isTrue,
      );
      expect(
        extractCircularEvents(
          circular: notice,
          text: 'Pagamento quota entro 15 gennaio 2027',
          ocr: true,
        ).single.needsReview,
        isTrue,
      );
      expect(
        extractCircularEvents(
          circular: notice,
          text: 'Classe II C: pagamento entro 15 gennaio 2027',
          schoolClass: 'I B',
        ).single.needsReview,
        isTrue,
      );
    },
  );
  test(
    'promemoria: anticipo di calendario, Roma, date certe e catch-up una sola volta',
    () {
      final events = extractCircularEvents(
        circular: notice,
        text: 'Pagamento quota entro 15 gennaio 2027',
      );
      final ledger = <String, Object?>{};
      final plan = planCircularAlarms(
        events: events,
        preferences: const CircularPreferences(enabled: true, advanceDays: 3),
        now: DateTime.utc(2027, 1, 1),
        ledger: ledger,
      );
      expect(plan.single.when.day, 12);
      expect(plan.single.when.hour, 9);
      expect(plan.single.event.startsAt!.day, 15);
      expect(
        planCircularAlarms(
          events: events,
          preferences: const CircularPreferences(),
          now: DateTime.utc(2027, 1, 1),
          ledger: ledger,
        ),
        isEmpty,
      );
      final now = DateTime.utc(2027, 1, 14, 10);
      final late = planCircularAlarms(
        events: events,
        preferences: const CircularPreferences(enabled: true, advanceDays: 3),
        now: now,
        ledger: ledger,
      );
      ledger[events.single.id] = late.single.when.toUtc().toIso8601String();
      expect(
        planCircularAlarms(
          events: events,
          preferences: const CircularPreferences(enabled: true, advanceDays: 0),
          now: now.add(const Duration(minutes: 1)),
          ledger: ledger,
        ),
        isEmpty,
      );
    },
  );
  test(
    'cambio DST e fine anno usano i componenti del calendario scolastico',
    () {
      final events = extractCircularEvents(
        circular: notice,
        text: 'Pagamento quota entro 29 marzo 2027',
      );
      final plan = planCircularAlarms(
        events: events,
        preferences: const CircularPreferences(enabled: true, advanceDays: 2),
        now: DateTime.utc(2027, 3, 1),
        ledger: {},
      );
      expect(plan.single.when.day, 27);
      expect(plan.single.when.hour, 9);
      final january = extractCircularEvents(
        circular: notice,
        text: 'Pagamento quota entro 2 gennaio 2027',
      );
      final rollover = planCircularAlarms(
        events: january,
        preferences: const CircularPreferences(enabled: true, advanceDays: 3),
        now: DateTime.utc(2026, 12, 1),
        ledger: {},
      );
      expect(rollover.single.when.year, 2026);
      expect(rollover.single.when.month, 12);
      expect(rollover.single.when.day, 30);
    },
  );
}
