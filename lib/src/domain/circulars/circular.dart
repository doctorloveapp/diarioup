import 'dart:typed_data';
import 'dart:convert';
import 'package:crypto/crypto.dart';

import '../homework/school_date.dart';

String circularHash(String value) =>
    sha256.convert(utf8.encode(value)).toString();

enum CircularTopic {
  earlyExit('Uscite anticipate'),
  lateEntry('Cambi di orario d’ingresso'),
  closure('Vacanze, chiusure e sospensioni delle lezioni'),
  payment('Pagamenti e scadenze'),
  trip('Gite e uscite didattiche'),
  authorization('Autorizzazioni e moduli'),
  meeting('Riunioni e colloqui'),
  other('Altro');

  const CircularTopic(this.label);
  final String label;
}

enum AttachmentStatus {
  queued,
  downloading,
  indexed,
  unreadable,
  unsupported,
  failed,
}

final class CircularAttachment {
  const CircularAttachment({
    required this.id,
    required this.name,
    required this.revision,
    this.status = AttachmentStatus.queued,
    this.pages = const [],
    this.size = 0,
  });
  final String id;
  final String name;
  final String revision;
  final AttachmentStatus status;
  final List<CircularPage> pages;
  final int size;
  CircularAttachmentFormat? get format =>
      CircularAttachmentFormat.fromName(name);
}

enum CircularAttachmentFormat {
  pdf,
  xlsx,
  docx,
  odt,
  zip,
  txt,
  csv,
  jpeg,
  png;

  static CircularAttachmentFormat? fromName(String name) {
    final normalized = name.trim().toLowerCase();
    return switch (normalized.split('.').last) {
      'pdf' when normalized.endsWith('.pdf') => pdf,
      'xlsx' when normalized.endsWith('.xlsx') => xlsx,
      'docx' when normalized.endsWith('.docx') => docx,
      'odt' when normalized.endsWith('.odt') => odt,
      'zip' when normalized.endsWith('.zip') => zip,
      'txt' when normalized.endsWith('.txt') => txt,
      'csv' when normalized.endsWith('.csv') => csv,
      'jpg' || 'jpeg' when normalized.contains('.') => jpeg,
      'png' when normalized.endsWith('.png') => png,
      _ => null,
    };
  }
}

final class CircularPage {
  const CircularPage({
    required this.number,
    required this.text,
    this.ocr = false,
    this.label,
  });
  final int number;
  final String text;
  final bool ocr;
  final String? label;
}

final class Circular {
  const Circular({
    required this.id,
    required this.title,
    required this.body,
    required this.revision,
    this.publishedAt,
    this.category,
    this.number,
    this.studentBoard = false,
    this.deleted = false,
    this.read = false,
    this.saved = false,
    this.officialReadRequested = false,
    this.officialAdhesionRequested = false,
    this.topics = const [],
    this.attachments = const [],
    this.events = const [],
  });
  final String id;
  final String title;
  final String body;
  final String revision;
  final DateTime? publishedAt;
  final String? category;
  final String? number;
  final bool studentBoard;
  final bool deleted;
  final bool read;
  final bool saved;
  final bool officialReadRequested;
  final bool officialAdhesionRequested;
  final List<CircularTopic> topics;
  final List<CircularAttachment> attachments;
  final List<CircularEvent> events;
  bool get incompleteIndex =>
      attachments.any((a) => a.status != AttachmentStatus.indexed);
  Iterable<CircularEvent> get datesToReview =>
      events.where((event) => event.needsReview && !event.cancelled);

  /// Includes attachment revisions and ignores local download state.
  String get archiveRevision => revisionWithAttachments(revision, attachments);

  static String revisionWithAttachments(
    String revision,
    Iterable<CircularAttachment> attachments,
  ) {
    final manifest =
        attachments
            .map((file) => jsonEncode([file.id, file.name, file.revision]))
            .toList()
          ..sort();
    return circularHash(jsonEncode([revision, manifest]));
  }
}

final class CircularEvent {
  const CircularEvent({
    required this.id,
    required this.circularId,
    required this.description,
    required this.evidence,
    required this.topic,
    this.startsAt,
    this.endsAt,
    this.hasTime = false,
    this.needsReview = false,
    this.attachmentId,
    this.page,
    this.cancelled = false,
    this.confirmedLocally = false,
  });
  final String id;
  final String circularId;
  final String description;
  final String evidence;
  final CircularTopic topic;

  /// Calendar components in the school's Europe/Rome timezone, not device UTC.
  final DateTime? startsAt;
  final DateTime? endsAt;
  final bool hasTime;
  final bool needsReview;
  final bool cancelled;
  final bool confirmedLocally;

  CircularEvent withConfirmedDate(DateTime date) => CircularEvent(
    id: circularHash('$id|$date'),
    circularId: circularId,
    description: description,
    evidence: evidence,
    topic: topic,
    startsAt: date,
    attachmentId: attachmentId,
    page: page,
    confirmedLocally: true,
  );
  final String? attachmentId;
  final int? page;
}

final class CircularSearchHit {
  const CircularSearchHit({
    required this.circular,
    required this.excerpt,
    this.attachmentName,
    this.attachmentId,
    this.page,
  });
  final Circular circular;
  final String excerpt;
  final String? attachmentName;
  final String? attachmentId;
  final int? page;
}

final class CircularPreferences {
  const CircularPreferences({this.enabled = false, this.advanceDays = 3});
  final bool enabled;
  final int advanceDays;
}

abstract interface class CircularPdfEngine {
  Future<List<CircularPage>> extract(Uint8List bytes);
  Future<CircularPage> recognizeImage(Uint8List bytes);
  Future<Uint8List> previewImage(Uint8List bytes);
  Future<Uint8List> render(Uint8List bytes, int page);
  Future<bool> saveCopy(Uint8List bytes, String name);
  Future<void> clearTemporaryFiles();
}

typedef CircularDeletionTarget = ({String id, String revision});

abstract interface class CircularRepository {
  Stream<List<Circular>> watch(String profileId);
  Future<List<CircularSearchHit>> search(String profileId, String query);
  Future<void> synchronize(String profileId);
  Future<void> retryAttachments(String profileId);

  /// Deletes only the confirmed revisions that are still expired.
  Future<int> deleteExpired(
    String profileId,
    Set<CircularDeletionTarget> targets,
  );
  Future<int> deletePendingReview(
    String profileId,
    CircularDeletionTarget target,
  );
  Future<void> confirmDate(
    String profileId,
    CircularDeletionTarget target,
    String eventId,
    SchoolDate date,
  );
  Future<void> setRead(String profileId, String circularId, bool value);
  Future<void> setSaved(String profileId, String circularId, bool value);
  Future<Uint8List> attachmentBytes(
    String profileId,
    String circularId,
    String attachmentId,
  );
  Future<CircularWorkbook> readWorkbook(
    String profileId,
    String circularId,
    String attachmentId,
  );
  Future<CircularPreferences> preferences(String profileId);
  Future<bool> setPreferences(
    String profileId,
    CircularPreferences preferences,
  );
  Future<void> reconcileNotifications(String profileId);
  Future<void> suspend();
}

typedef CircularWorkbook = List<CircularSheet>;

final class CircularSheet {
  const CircularSheet({required this.name, required this.rows});

  final String name;
  final List<CircularSheetRow> rows;
}

final class CircularSheetRow {
  const CircularSheetRow(this.number, this.cells);

  final int number;
  // Zero-based column positions, preserving gaps between populated cells.
  final Map<int, String> cells;
}
