import 'package:html/parser.dart' as html;
import '../../domain/circulars/circular.dart';

String circularPlainText(String value) =>
    html
        .parse(
          value.replaceAll(
            RegExp(r'<br\s*/?>|</(?:p|div|li|tr)>', caseSensitive: false),
            '\n',
          ),
        )
        .body
        ?.text
        .trim() ??
    '';
String normalizeCircularText(String value) {
  var text = value.toLowerCase();
  for (final entry in const {
    'à': 'a',
    'á': 'a',
    'è': 'e',
    'é': 'e',
    'ì': 'i',
    'í': 'i',
    'ò': 'o',
    'ó': 'o',
    'ù': 'u',
    'ú': 'u',
  }.entries) {
    text = text.replaceAll(entry.key, entry.value);
  }
  return text.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

List<CircularTopic> classifyCircular(String text) {
  final value = normalizeCircularText(text);
  final result = <CircularTopic>[];
  void match(CircularTopic topic, String expression) {
    if (RegExp(expression).hasMatch(value)) result.add(topic);
  }

  match(
    CircularTopic.earlyExit,
    r'uscit[ae] anticipat|usciranno|uscita (?:alle|ore)|termine delle lezioni alle',
  );
  match(
    CircularTopic.lateEntry,
    r'ingress[oi] (?:posticipat|alle|ore)|entr(?:ata|eranno|ano) (?:posticipat|alle)|inizio delle lezioni alle|lezioni inizieranno alle',
  );
  match(
    CircularTopic.closure,
    r'sospensione delle lezioni|lezioni (?:sono |saranno )?sospese|scuola (?:chiusa|restera chiusa)|chiusura (?:della scuola|del plesso)|vacanze (?:natalizie|pasquali) (?:dal|da|inizieranno|saranno)|giorni di vacanza',
  );
  match(
    CircularTopic.payment,
    r'\b(?:versare|pagare|(?:versamento|pagamento) (?:di|della|quota|entro)|quota da versare|avviso di pagamento|scadenza pagopa)\b',
  );
  match(
    CircularTopic.trip,
    r'gita|viaggio d istruzione|uscit[ae] didattic|visita guidata|viaggio di istruzione',
  );
  match(
    CircularTopic.authorization,
    r'autorizzazione|consenso|modulo da|consegna(?:re)? (?:il |del )?modulo|compilare',
  );
  match(
    CircularTopic.meeting,
    r'colloqui|riunione|incontro (?:con|scuola)|assemblea|consiglio di classe',
  );
  return result.isEmpty ? [CircularTopic.other] : result;
}

DateTime? parseCircularDate(String value) {
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value.trim());
  final italian = RegExp(
    r'^(\d{1,2})/(\d{1,2})/(\d{4})',
  ).firstMatch(value.trim());
  if (iso != null) {
    return _checkedDate(
      int.parse(iso[1]!),
      int.parse(iso[2]!),
      int.parse(iso[3]!),
    );
  }
  if (italian != null) {
    return _checkedDate(
      int.parse(italian[3]!),
      int.parse(italian[2]!),
      int.parse(italian[1]!),
    );
  }
  return null;
}

DateTime? _checkedDate(
  int year,
  int month,
  int day, [
  int hour = 0,
  int minute = 0,
]) {
  final date = DateTime.utc(year, month, day, hour, minute);
  return date.year == year &&
          date.month == month &&
          date.day == day &&
          hour >= 0 &&
          hour < 24 &&
          minute >= 0 &&
          minute < 60 &&
          year >= 2000 &&
          year <= 2100
      ? date
      : null;
}

const _months = [
  'gennaio',
  'febbraio',
  'marzo',
  'aprile',
  'maggio',
  'giugno',
  'luglio',
  'agosto',
  'settembre',
  'ottobre',
  'novembre',
  'dicembre',
];
final _datePattern = RegExp(
  r'\b(?:(\d{1,2})[/.](\d{1,2})[/.](\d{4})|(\d{1,2})\s+(gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre)\s+(\d{4})|(\d{4})-(\d{2})-(\d{2}))\b',
  caseSensitive: false,
);
final _sameMonthRange = RegExp(
  r'\bdal\s+(\d{1,2})\s+al\s+(\d{1,2})\s+(gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre)\s+(\d{4})\b',
  caseSensitive: false,
);

List<CircularEvent> extractCircularEvents({
  required Circular circular,
  required String text,
  String? attachmentId,
  int? page,
  bool ocr = false,
  String? schoolClass,
}) {
  final result = <CircularEvent>[];
  final paragraphs = text
      .replaceAllMapped(
        RegExp(
          r'\b(entro(?: il)?|dal|al|alle|ore|giorno) *\r?\n *(?=\d)',
          caseSensitive: false,
        ),
        (match) => '${match[1]} ',
      )
      .replaceAllMapped(
        RegExp(
          r'(\d{1,2}) *\r?\n *(?=(?:' + _months.join('|') + r')\b)',
          caseSensitive: false,
        ),
        (match) => '${match[1]} ',
      )
      .replaceAllMapped(
        RegExp(
          r'(' + _months.join('|') + r') *\r?\n *(?=\d{4}\b)',
          caseSensitive: false,
        ),
        (match) => '${match[1]} ',
      );
  // Keep nearby context; a bare document header date is never an event.
  for (final raw in paragraphs.split(RegExp(r'[\n;!?]+|\.(?!\d)'))) {
    final evidence = raw.trim();
    if (evidence.isEmpty) continue;
    final normalized = normalizeCircularText(evidence);
    final topics = classifyCircular(evidence);
    final operational =
        topics.any((t) => t != CircularTopic.other) ||
        RegExp(
          r'\b(entro|scadenza|termine|si terra|si svolgera|convocazione|consegnare|evento)\b',
        ).hasMatch(normalized);
    if (!operational ||
        RegExp(
          r'^(?:data di pubblicazione|pubblicat[oa]|protocollo|prot |firmat[oa]|firma digitale)',
        ).hasMatch(normalized)) {
      continue;
    }
    // Both endpoints share the expressly stated month and year in "dal 3 al
    // 6 gennaio 2027". Preserve the original wording in the calendar.
    final datedText = topics.contains(CircularTopic.closure)
        ? evidence.replaceAllMapped(
            _sameMonthRange,
            (m) => 'dal ${m[1]} ${m[3]} ${m[4]} al ${m[2]} ${m[3]} ${m[4]}',
          )
        : evidence;
    final matches = _datePattern.allMatches(datedText).toList();
    final ambiguous =
        ocr ||
        RegExp(
          r'anziche|da confermare|data indicativa|da definire',
        ).hasMatch(normalized);
    final cancelled = RegExp(r'\bannullat[oaie]\b').hasMatch(normalized);
    final recipient = RegExp(
      r'classe\s+([IVX1-5]+)\s*([A-Z])\b',
      caseSensitive: false,
    ).firstMatch(evidence);
    final otherClass =
        recipient != null &&
        schoolClass != null &&
        normalizeCircularText('${recipient[1]} ${recipient[2]}') !=
            normalizeCircularText(schoolClass);
    for (var index = 0; index < matches.length; index++) {
      final match = matches[index];
      final year = int.parse(match[3] ?? match[6] ?? match[7]!);
      final month = match[2] != null
          ? int.parse(match[2]!)
          : match[5] != null
          ? _months.indexOf(match[5]!.toLowerCase()) + 1
          : int.parse(match[8]!);
      final day = int.parse(match[1] ?? match[4] ?? match[9]!);
      final timeContext = datedText.substring(
        match.end,
        index + 1 < matches.length ? matches[index + 1].start : null,
      );
      final time = RegExp(
        r'(?:alle|ore)\s*(\d{1,2})(?:[:.](\d{2}))?\b',
        caseSensitive: false,
      ).firstMatch(timeContext);
      final date = _checkedDate(
        year,
        month,
        day,
        int.parse(time?[1] ?? '0'),
        int.parse(time?[2] ?? '0'),
      );
      DateTime? end;
      if (topics.contains(CircularTopic.closure) &&
          index + 1 < matches.length &&
          RegExp(
            r'\bdal\s*$',
            caseSensitive: false,
          ).hasMatch(datedText.substring(0, match.start)) &&
          RegExp(r'^\s*al\s*$', caseSensitive: false).hasMatch(timeContext)) {
        final next = matches[index + 1];
        end = _checkedDate(
          int.parse(next[3] ?? next[6] ?? next[7]!),
          next[2] != null
              ? int.parse(next[2]!)
              : next[5] != null
              ? _months.indexOf(next[5]!.toLowerCase()) + 1
              : int.parse(next[8]!),
          int.parse(next[1] ?? next[4] ?? next[9]!),
        );
        index++;
      }
      final topic = topics.first;
      final invalidRange =
          end != null &&
          date != null &&
          (end.isBefore(date) || end.difference(date).inDays > 366);
      result.add(
        CircularEvent(
          id: circularHash(
            '${circular.id}|${topic.name}|$date|$end|${time != null}',
          ),
          circularId: circular.id,
          description: evidence.length > 180
              ? '${evidence.substring(0, 177)}…'
              : evidence,
          evidence: evidence,
          topic: topic,
          startsAt: date,
          endsAt: end,
          hasTime: time != null,
          needsReview: ambiguous || otherClass || date == null || invalidRange,
          cancelled: cancelled,
          attachmentId: attachmentId,
          page: page,
        ),
      );
    }
    // Missing years stay visible for verification, never guessed from publication.
    if (matches.isEmpty &&
        RegExp(
          r'\b\d{1,2}(?:/\d{1,2}|\s+(?:gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre))\b',
          caseSensitive: false,
        ).hasMatch(evidence)) {
      result.add(
        CircularEvent(
          id: circularHash('${circular.id}|review|$evidence'),
          circularId: circular.id,
          description: circular.title,
          evidence: evidence,
          topic: topics.first,
          needsReview: true,
          attachmentId: attachmentId,
          page: page,
        ),
      );
    }
  }
  return result;
}
