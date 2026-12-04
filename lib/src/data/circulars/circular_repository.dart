import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;
import '../../domain/circulars/circular.dart';
import '../../domain/circulars/circular_expiration.dart';
import '../../domain/errors/didup_failure.dart';
import '../../domain/diagnostics/diagnostic_event.dart';
import '../../domain/homework/school_date.dart';
import '../auth/session_store.dart';
import '../database/app_database.dart';
import 'circular_analysis.dart';
import 'circular_source.dart';
import 'circular_workbook_reader.dart';
import 'circular_attachment_reader.dart';
import 'circular_notifications.dart';

final class LocalCircularRepository implements CircularRepository {
  LocalCircularRepository({
    required this.database,
    required this.source,
    required this.sessions,
    required this.pdf,
    required this.notifications,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;
  final AppDatabase database;
  final CircularSource source;
  final SessionStore sessions;
  final CircularPdfEngine pdf;
  final CircularNotifications notifications;
  final DateTime Function() _now;
  CancelToken _token = CancelToken();
  Future<void>? _pending;
  int _generation = 0;
  bool _searchFallbackReported = false;

  Future<String> _account(String profileId) async {
    final session = await sessions.read();
    if (session == null ||
        session.activeProfileId != profileId ||
        !session.profiles.containsKey(profileId)) {
      throw const SessionExpiredFailure();
    }
    return '${session.schoolCode}|${session.username}|$profileId';
  }

  Future<void> _guard(String profileId, String account, int generation) async {
    final current = await _account(profileId);
    if (generation != _generation || current != account) {
      throw const SessionExpiredFailure();
    }
  }

  @override
  Stream<List<Circular>> watch(String profileId) async* {
    final id = await database.internalProfileId(profileId);
    yield* database
        .customSelect(
          'SELECT source_id FROM circular_records WHERE profile_id = ?',
          variables: [Variable(id)],
          readsFrom: {
            database.circularRecords,
            database.circularFiles,
            database.circularLocalStates,
            database.circularCalendarEvents,
          },
        )
        .watch()
        .asyncMap((_) => database.transaction(() => _load(id)));
  }

  Future<List<Circular>> _load(String profileId) async {
    final records =
        await (database.select(database.circularRecords)
              ..where(
                (t) => t.profileId.equals(profileId) & t.removed.equals(false),
              )
              ..orderBy([
                (t) => OrderingTerm.desc(t.publishedAt),
                (t) => OrderingTerm.asc(t.sourceId),
              ]))
            .get();
    // Archive/UI reads must not materialize all original PDFs in Dart memory.
    final files = await database
        .customSelect(
          '''SELECT circular_id,source_id,name,revision,status,pages_json,
      COALESCE(length(original),0) AS size FROM circular_files WHERE profile_id = ?''',
          variables: [Variable(profileId)],
        )
        .get();
    final states = await (database.select(
      database.circularLocalStates,
    )..where((t) => t.profileId.equals(profileId))).get();
    final events = await (database.select(
      database.circularCalendarEvents,
    )..where((t) => t.profileId.equals(profileId))).get();
    return [
      for (final row in records)
        (() {
          final data = jsonDecode(row.recordJson) as Map<String, Object?>;
          final state = states
              .where((s) => s.circularId == row.sourceId)
              .firstOrNull;
          final attachments = [
            for (final file in files.where(
              (f) => f.read<String>('circular_id') == row.sourceId,
            ))
              CircularAttachment(
                id: file.read<String>('source_id'),
                name: file.read<String>('name'),
                revision: file.read<String>('revision'),
                status: AttachmentStatus.values.byName(
                  file.read<String>('status'),
                ),
                size: file.read<int>('size'),
                pages: switch (file.read<String>('status')) {
                  'indexed' ||
                  'unreadable' => _pages(file.read<String>('pages_json')),
                  _ => const [],
                },
              ),
          ];
          final calendar = events.where(
            (event) => event.circularId == row.sourceId,
          );
          final localDates = {
            for (final event in calendar)
              if (event.eventId.startsWith(_confirmedDatePrefix))
                event.eventId: DateTime.parse(
                  jsonDecode(event.eventJson) as String,
                ),
          };
          final revision = localDates.isEmpty
              ? null
              : Circular.revisionWithAttachments(row.revision, attachments);
          return Circular(
            id: row.sourceId,
            title: data['title']! as String,
            body: data['body']! as String,
            revision: row.revision,
            publishedAt: row.publishedAt == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(
                    row.publishedAt!,
                    isUtc: true,
                  ),
            category: data['category'] as String?,
            number: data['number'] as String?,
            studentBoard: data['studentBoard'] == true,
            officialReadRequested: data['officialReadRequested'] == true,
            officialAdhesionRequested:
                data['officialAdhesionRequested'] == true,
            read: state?.isRead ?? false,
            saved: state?.isSaved ?? false,
            topics: (data['topics'] as List<Object?>? ?? const [])
                .whereType<String>()
                .map((name) => CircularTopic.values.byName(name))
                .toList(),
            attachments: attachments,
            events: [
              for (final event in calendar)
                if (!event.eventId.startsWith(_confirmedDatePrefix))
                  _applyLocalDate(
                    _decodeEvent(event.eventJson),
                    localDates[_confirmedDateId(revision, event.eventId)],
                  ),
            ],
          );
        })(),
    ];
  }

  Map<String, Object?> _metadata(
    Circular circular,
    List<CircularTopic> topics,
  ) => {
    'title': circular.title,
    'body': circular.body,
    'category': circular.category,
    'number': circular.number,
    'studentBoard': circular.studentBoard,
    'officialReadRequested': circular.officialReadRequested,
    'officialAdhesionRequested': circular.officialAdhesionRequested,
    'topics': topics.map((t) => t.name).toList(),
  };

  @override
  Future<void> synchronize(String profileId) {
    final active = _pending;
    if (active != null) return active;
    final operation = _synchronize(profileId);
    _pending = operation;
    return operation.whenComplete(() {
      if (identical(_pending, operation)) _pending = null;
    });
  }

  Future<void> _synchronize(String profileId) async {
    final generation = _generation;
    final account = await _account(profileId);
    final id = await database.internalProfileId(profileId);
    Object? failure;
    for (final studentBoard in [false, true]) {
      try {
        final records = await source.fetch(profileId, studentBoard);
        await _guard(profileId, account, generation);
        await database.transaction(() async {
          for (final circular in records) {
            await _guard(profileId, account, generation);
            if (circular.deleted) {
              await (database.update(database.circularRecords)..where(
                    (t) =>
                        t.profileId.equals(id) & t.sourceId.equals(circular.id),
                  ))
                  .write(const CircularRecordsCompanion(removed: Value(true)));
              await database.customStatement(
                'DELETE FROM circular_search WHERE profile_id = ? AND circular_id = ?',
                [id, circular.id],
              );
              await (database.delete(database.circularFiles)..where(
                    (t) =>
                        t.profileId.equals(id) &
                        t.circularId.equals(circular.id),
                  ))
                  .go();
              await (database.delete(database.circularCalendarEvents)..where(
                    (t) =>
                        t.profileId.equals(id) &
                        t.circularId.equals(circular.id),
                  ))
                  .go();
              continue;
            }
            final discarded =
                await (database.select(database.circularDeletionMarkers)..where(
                      (marker) =>
                          marker.profileId.equals(id) &
                          marker.sourceId.equals(circular.id) &
                          marker.revision.equals(circular.archiveRevision),
                    ))
                    .getSingleOrNull();
            if (discarded != null) continue;
            await database
                .into(database.circularRecords)
                .insertOnConflictUpdate(
                  CircularRecordsCompanion.insert(
                    profileId: id,
                    sourceId: circular.id,
                    recordJson: jsonEncode(
                      _metadata(
                        circular,
                        classifyCircular('${circular.title}\n${circular.body}'),
                      ),
                    ),
                    revision: circular.revision,
                    publishedAt: Value(
                      circular.publishedAt?.millisecondsSinceEpoch,
                    ),
                    removed: const Value(false),
                  ),
                );
            final files = database.circularFiles;
            final hasOriginal = files.original.isNotNull();
            final oldRows =
                await (database.selectOnly(files)
                      ..addColumns([
                        files.sourceId,
                        files.revision,
                        files.status,
                        hasOriginal,
                      ])
                      ..where(
                        files.profileId.equals(id) &
                            files.circularId.equals(circular.id),
                      ))
                    .get();
            final old = {
              for (final row in oldRows) row.read(files.sourceId)!: row,
            };
            for (final attachment in circular.attachments) {
              final existing = old[attachment.id];
              if (existing?.read(files.revision) == attachment.revision &&
                  !(existing?.read(files.status) ==
                          AttachmentStatus.unsupported.name &&
                      existing?.read(hasOriginal) == false)) {
                continue;
              }
              await database
                  .into(database.circularFiles)
                  .insertOnConflictUpdate(
                    CircularFilesCompanion.insert(
                      profileId: id,
                      circularId: circular.id,
                      sourceId: attachment.id,
                      name: attachment.name,
                      revision: attachment.revision,
                      status: AttachmentStatus.queued.name,
                      // The original and index belong to the previous revision.
                      original: const Value(null),
                      pagesJson: const Value('[]'),
                    ),
                  );
            }
            // Only an explicit attachment list in this confirmed record can
            // remove its files. Missing notices in a partial response never do.
            for (final obsolete in old.keys.where(
              (id) => !circular.attachments.any((a) => a.id == id),
            )) {
              await (database.delete(database.circularFiles)..where(
                    (t) =>
                        t.profileId.equals(id) &
                        t.circularId.equals(circular.id) &
                        t.sourceId.equals(obsolete),
                  ))
                  .go();
            }
          }
        });
      } on Object catch (error) {
        failure = error;
      }
    }
    await _guard(profileId, account, generation);
    await _analyze(id, profileId, account, generation);
    await _drain(id, profileId, account, generation);
    await _guard(profileId, account, generation);
    if (failure != null) Error.throwWithStackTrace(failure, StackTrace.current);
    await database
        .into(database.circularSettings)
        .insertOnConflictUpdate(
          CircularSettingsCompanion.insert(
            profileId: id,
            lastSuccess: Value(DateTime.now().toUtc()),
          ),
        );
  }

  Future<void> _drain(
    String id,
    String profileId,
    String account,
    int generation,
  ) async {
    for (final circular in await _load(id)) {
      for (final file in circular.attachments.where(
        (a) =>
            a.status == AttachmentStatus.queued ||
            a.status == AttachmentStatus.downloading,
      )) {
        await _guard(profileId, account, generation);
        final attachment = database.circularFiles;
        final update = database.update(attachment)
          ..where(
            (t) =>
                t.profileId.equals(id) &
                t.circularId.equals(circular.id) &
                t.sourceId.equals(file.id) &
                t.revision.equals(file.revision),
          );
        Future<int> status(AttachmentStatus state) =>
            update.write(CircularFilesCompanion(status: Value(state.name)));

        try {
          if (await status(AttachmentStatus.downloading) == 0) continue;
          final stored = file.size > 0
              ? await (database.select(attachment)..where(
                      (t) =>
                          t.profileId.equals(id) &
                          t.circularId.equals(circular.id) &
                          t.sourceId.equals(file.id) &
                          t.revision.equals(file.revision),
                    ))
                    .getSingleOrNull()
              : null;
          final bytes =
              stored?.original ??
              await source.download(profileId, circular, file, _token);
          await _guard(profileId, account, generation);
          if (stored?.original == null) {
            final size = await database
                .customSelect(
                  'SELECT COALESCE(SUM(length(original)),0) AS size FROM circular_files',
                )
                .getSingle();
            if (size.read<int>('size') + bytes.length > 250 * 1024 * 1024) {
              await status(AttachmentStatus.failed);
              continue;
            }
            await _guard(profileId, account, generation);
            // A complete original is usable even if text extraction fails.
            await update.write(CircularFilesCompanion(original: Value(bytes)));
          }
          List<CircularPage> pages;
          try {
            pages = await extractCircularAttachment(bytes, file.format, pdf);
          } on Object {
            pages = const [];
          }
          await _guard(profileId, account, generation);
          final readable = pages.any(
            (p) => p.text.trim().isNotEmpty || p.label != null,
          );
          await update.write(
            CircularFilesCompanion(
              pagesJson: Value(
                jsonEncode([
                  for (final page in pages)
                    {
                      'number': page.number,
                      'text': page.text,
                      'ocr': page.ocr,
                      if (page.label != null) 'label': page.label,
                    },
                ]),
              ),
              status: Value(
                (file.format == null
                        ? AttachmentStatus.unsupported
                        : readable
                        ? AttachmentStatus.indexed
                        : AttachmentStatus.unreadable)
                    .name,
              ),
            ),
          );
        } on Object catch (error) {
          await _guard(profileId, account, generation);
          if (error is NetworkFailure || error is RequestTimeoutFailure) {
            await status(AttachmentStatus.queued);
            return;
          }
          await status(AttachmentStatus.failed);
        }
        await _analyze(id, profileId, account, generation, only: circular.id);
        await Future<void>.delayed(Duration.zero);
      }
    }
  }

  Future<void> _analyze(
    String id,
    String profileId,
    String account,
    int generation, {
    String? only,
  }) async {
    final schoolClass =
        (await sessions.read())?.profiles[profileId]?.schoolClassLabel;
    for (final circular in await _load(id)) {
      if (only != null && circular.id != only) continue;
      await _guard(profileId, account, generation);
      final events = <String, CircularEvent>{};
      final text = StringBuffer('${circular.title}\n${circular.body}');
      void collect(
        String content, {
        String? attachmentId,
        int? page,
        bool ocr = false,
      }) {
        for (final event in extractCircularEvents(
          circular: circular,
          text: content,
          attachmentId: attachmentId,
          page: page,
          ocr: ocr,
          schoolClass: schoolClass,
        )) {
          // Prefer non-OCR evidence when the same date occurs in several sources.
          final previous = events[event.id];
          if (previous == null ||
              (previous.needsReview && !event.needsReview)) {
            events[event.id] = event;
          }
        }
      }

      collect(circular.body);
      for (final attachment in circular.attachments) {
        for (final page in attachment.pages) {
          text.write('\n${page.text}');
          collect(
            page.text,
            attachmentId: attachment.id,
            page: page.number,
            ocr: page.ocr,
          );
        }
      }
      await database.transaction(() async {
        final updated =
            await (database.update(database.circularRecords)..where(
                  (t) =>
                      t.profileId.equals(id) &
                      t.sourceId.equals(circular.id) &
                      t.revision.equals(circular.revision) &
                      t.removed.equals(false),
                ))
                .write(
                  CircularRecordsCompanion(
                    recordJson: Value(
                      jsonEncode(
                        _metadata(circular, classifyCircular(text.toString())),
                      ),
                    ),
                  ),
                );
        if (updated == 0) return;
        // A manual date belongs to the exact notice and attachment revision
        // that the user reviewed. Parsing again preserves that confirmation.
        final revision = circular.archiveRevision;
        await (database.delete(database.circularCalendarEvents)..where(
              (t) =>
                  t.profileId.equals(id) &
                  t.circularId.equals(circular.id) &
                  t.eventId.like('$_confirmedDatePrefix%') &
                  t.eventId.like('$_confirmedDatePrefix$revision:%').not(),
            ))
            .go();
        final pendingPdf = circular.attachments.any(
          (a) => a.format != null && a.status != AttachmentStatus.indexed,
        );
        final explicitCorrection =
            RegExp(
              r'rinviat|rettific|annullat',
              caseSensitive: false,
            ).hasMatch(circular.body) &&
            events.values.any((e) => !e.needsReview);
        if (!pendingPdf || explicitCorrection) {
          await (database.delete(database.circularCalendarEvents)..where(
                (t) =>
                    t.profileId.equals(id) &
                    t.circularId.equals(circular.id) &
                    t.eventId.like('$_confirmedDatePrefix%').not(),
              ))
              .go();
        }
        for (final event in events.values) {
          await database
              .into(database.circularCalendarEvents)
              .insertOnConflictUpdate(
                CircularCalendarEventsCompanion.insert(
                  profileId: id,
                  eventId: event.id,
                  circularId: circular.id,
                  eventJson: _encodeEvent(event),
                ),
              );
        }
        await database.customStatement(
          'DELETE FROM circular_search WHERE profile_id = ? AND circular_id = ?',
          [id, circular.id],
        );
        Future<void> index(
          String attachment,
          int page,
          String number,
          String title,
          String body,
          String pdfText,
        ) => database.customStatement(
          'INSERT INTO circular_search(profile_id,circular_id,attachment_id,page,number,title,body,attachment_text) VALUES (?,?,?,?,?,?,?,?)',
          [id, circular.id, attachment, page, number, title, body, pdfText],
        );
        await index(
          '',
          0,
          circular.number ?? '',
          circular.title,
          circular.body,
          '',
        );
        for (final attachment in circular.attachments) {
          for (final page in attachment.pages) {
            await index(
              attachment.id,
              page.number,
              '',
              '',
              '',
              [if (page.label != null) page.label!, page.text].join('\n'),
            );
          }
        }
        await _guard(profileId, account, generation);
      });
    }
    await _guard(profileId, account, generation);
    // Notification availability must not block automatic PDF processing.
    try {
      await _reconcileNotifications(profileId, account, generation);
    } on Object {
      // OS notification failures never prevent archiving or indexing PDFs.
    }
  }

  @override
  Future<List<CircularSearchHit>> search(String profileId, String query) async {
    final id = await database.internalProfileId(profileId);
    final circulars = await _load(id);
    final tokens = normalizeCircularText(
      query,
    ).split(' ').where((v) => v.isNotEmpty).take(16).toList();
    if (tokens.isEmpty) {
      return query.trim().isEmpty
          ? [
              for (final c in circulars)
                CircularSearchHit(circular: c, excerpt: c.body),
            ]
          : [];
    }
    final match = tokens.map((t) => '"$t"*').join(' AND ');
    try {
      final rows = await database
          .customSelect(
            '''SELECT circular_id, attachment_id, page,
        snippet(circular_search,-1,'','',' … ',32) AS excerpt,
        bm25(circular_search,0,0,0,0,100,20,5,1) AS score
        FROM circular_search WHERE circular_search MATCH ? AND profile_id = ?
        ORDER BY score ASC LIMIT 1000''',
            variables: [Variable(match), Variable(id)],
          )
          .get();
      final found = <String, CircularSearchHit>{};
      for (final row in rows) {
        final circular = circulars
            .where((c) => c.id == row.read<String>('circular_id'))
            .firstOrNull;
        if (circular == null || found.containsKey(circular.id)) continue;
        final attachment = circular.attachments
            .where((a) => a.id == row.read<String>('attachment_id'))
            .firstOrNull;
        found[circular.id] = CircularSearchHit(
          circular: circular,
          excerpt: row.read<String>('excerpt'),
          attachmentName: attachment?.name,
          attachmentId: attachment?.id,
          page: attachment == null ? null : row.read<int>('page'),
        );
      }
      if (found.isNotEmpty) return found.values.toList();
      final compatible = _compatibleSearch(circulars, tokens);
      if (compatible.isNotEmpty) await _reportSearchFallback();
      return compatible;
    } on Object {
      await _reportSearchFallback();
      return _compatibleSearch(circulars, tokens);
    }
  }

  Future<void> _reportSearchFallback() async {
    if (_searchFallbackReported) return;
    _searchFallbackReported = true;
    await database.recordDiagnosticEvent(
      area: DiagnosticArea.storage,
      code: DiagnosticCode.circularSearchFallback,
      occurredAt: DateTime.now().toUtc(),
    );
  }

  List<CircularSearchHit> _compatibleSearch(
    List<Circular> circulars,
    List<String> tokens,
  ) {
    bool matches(String text) {
      final words = normalizeCircularText(text).split(' ');
      return tokens.every(
        (token) => words.any((word) => word.startsWith(token)),
      );
    }

    final results = <(int, CircularSearchHit)>[];
    for (final circular in circulars) {
      var score = 0;
      var excerpt = circular.body;
      CircularAttachment? origin;
      CircularPage? page;
      if (circular.number != null &&
          normalizeCircularText(circular.number!) == tokens.join(' ')) {
        score = 1000;
      }
      if (matches(circular.title) && score < 100) {
        score = 100;
        excerpt = circular.title;
      }
      if (matches(circular.body) && score < 20) {
        score = 20;
        excerpt = circular.body;
      }
      for (final attachment in circular.attachments) {
        for (final candidate in attachment.pages) {
          if (score < 5 && matches(candidate.text)) {
            score = 5;
            excerpt = candidate.text;
            origin = attachment;
            page = candidate;
          }
        }
      }
      if (score == 0) continue;
      final normalized = normalizeCircularText(excerpt);
      final index = normalized.indexOf(tokens.first);
      final start = (index < 32 ? 0 : index - 32).clamp(0, excerpt.length);
      final end = (start + 260).clamp(start, excerpt.length);
      results.add((
        score,
        CircularSearchHit(
          circular: circular,
          excerpt: excerpt.substring(start, end),
          attachmentName: origin?.name,
          attachmentId: origin?.id,
          page: page?.number,
        ),
      ));
    }
    results.sort((a, b) {
      final score = b.$1.compareTo(a.$1);
      return score != 0
          ? score
          : (b.$2.circular.publishedAt?.millisecondsSinceEpoch ?? 0).compareTo(
              a.$2.circular.publishedAt?.millisecondsSinceEpoch ?? 0,
            );
    });
    return results.map((item) => item.$2).toList();
  }

  @override
  Future<int> deleteExpired(
    String profileId,
    Set<CircularDeletionTarget> targets,
  ) {
    final today = circularSchoolDay(_now());
    return _deleteLocal(
      profileId,
      targets,
      (circular) => isExpiredCircular(circular, today),
    );
  }

  @override
  Future<int> deletePendingReview(
    String profileId,
    CircularDeletionTarget target,
  ) => _deleteLocal(profileId, {
    target,
  }, (circular) => circular.datesToReview.isNotEmpty);

  Future<int> _deleteLocal(
    String profileId,
    Set<CircularDeletionTarget> targets,
    bool Function(Circular) isEligible,
  ) async {
    if (targets.isEmpty) return 0;
    final generation = _generation;
    final account = await _account(profileId);
    final id = await database.internalProfileId(profileId);
    await pdf.clearTemporaryFiles();
    final removed = await database.transaction(() async {
      await _guard(profileId, account, generation);
      final selected = (await _load(id)).where(
        (circular) =>
            targets.contains((
              id: circular.id,
              revision: circular.archiveRevision,
            )) &&
            isEligible(circular),
      );
      var count = 0;
      var hasFiles = false;
      for (final circular in selected) {
        hasFiles |= circular.attachments.any((file) => file.size > 0);
        await database
            .into(database.circularDeletionMarkers)
            .insert(
              CircularDeletionMarkersCompanion.insert(
                profileId: id,
                sourceId: circular.id,
                revision: circular.archiveRevision,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        await (database.delete(database.circularFiles)..where(
              (t) => t.profileId.equals(id) & t.circularId.equals(circular.id),
            ))
            .go();
        await (database.delete(database.circularCalendarEvents)..where(
              (t) => t.profileId.equals(id) & t.circularId.equals(circular.id),
            ))
            .go();
        await (database.delete(database.circularLocalStates)..where(
              (t) => t.profileId.equals(id) & t.circularId.equals(circular.id),
            ))
            .go();
        await database.customStatement(
          'DELETE FROM circular_search WHERE profile_id = ? AND circular_id = ?',
          [id, circular.id],
        );
        count +=
            await (database.delete(database.circularRecords)..where(
                  (t) =>
                      t.profileId.equals(id) & t.sourceId.equals(circular.id),
                ))
                .go();
      }
      await _guard(profileId, account, generation);
      return (count: count, hasFiles: hasFiles);
    });
    if (removed.hasFiles) {
      try {
        await database.customStatement('VACUUM');
      } on SqliteException {
        // If disk space prevents compaction, securely deleted BLOB pages can
        // still be reused by SQLite for later downloads.
      }
    }
    if (removed.count > 0) {
      await _refreshNotifications(profileId, account, generation);
    }
    return removed.count;
  }

  @override
  Future<void> confirmDate(
    String profileId,
    CircularDeletionTarget target,
    String eventId,
    SchoolDate date,
  ) async {
    final day = DateTime.utc(date.year, date.month, date.day);
    if (day.year != date.year ||
        day.month != date.month ||
        day.day != date.day) {
      throw ArgumentError('Data operativa non valida.');
    }
    final generation = _generation;
    final account = await _account(profileId);
    final id = await database.internalProfileId(profileId);
    await database.transaction(() async {
      await _guard(profileId, account, generation);
      final circular = (await _load(
        id,
      )).where((c) => c.id == target.id).firstOrNull;
      if (circular == null ||
          circular.archiveRevision != target.revision ||
          !circular.datesToReview.any((event) => event.id == eventId)) {
        throw const InvalidPayloadFailure('La data da verificare è cambiata.');
      }
      await database
          .into(database.circularCalendarEvents)
          .insertOnConflictUpdate(
            CircularCalendarEventsCompanion.insert(
              profileId: id,
              eventId: _confirmedDateId(target.revision, eventId),
              circularId: target.id,
              eventJson: jsonEncode(day.toIso8601String()),
            ),
          );
      await _guard(profileId, account, generation);
    });
    await _refreshNotifications(profileId, account, generation);
  }

  Future<void> _refreshNotifications(
    String profileId,
    String account,
    int generation,
  ) async {
    try {
      await _reconcileNotifications(profileId, account, generation);
    } on Object {
      // The schedule is reconciled again on the next sync or app resume.
    }
  }

  @override
  Future<void> retryAttachments(String profileId) async {
    final id = await database.internalProfileId(profileId);
    await (database.update(database.circularFiles)..where(
          (t) =>
              t.profileId.equals(id) &
              (t.status.equals(AttachmentStatus.failed.name) |
                  t.status.equals(AttachmentStatus.unreadable.name)),
        ))
        .write(
          CircularFilesCompanion(status: Value(AttachmentStatus.queued.name)),
        );
    await synchronize(profileId);
  }

  Future<void> _state(
    String profileId,
    String circularId, {
    bool? read,
    bool? saved,
  }) async {
    final id = await database.internalProfileId(profileId);
    await database
        .into(database.circularLocalStates)
        .insertOnConflictUpdate(
          CircularLocalStatesCompanion.insert(
            profileId: id,
            circularId: circularId,
            isRead: read == null ? const Value.absent() : Value(read),
            isSaved: saved == null ? const Value.absent() : Value(saved),
          ),
        );
  }

  @override
  Future<void> setRead(String profileId, String circularId, bool value) =>
      _state(profileId, circularId, read: value);
  @override
  Future<void> setSaved(String profileId, String circularId, bool value) =>
      _state(profileId, circularId, saved: value);

  @override
  Future<Uint8List> attachmentBytes(
    String profileId,
    String circularId,
    String attachmentId,
  ) async {
    await _account(profileId);
    final id = await database.internalProfileId(profileId);
    final row =
        await (database.select(database.circularFiles)..where(
              (t) =>
                  t.profileId.equals(id) &
                  t.circularId.equals(circularId) &
                  t.sourceId.equals(attachmentId),
            ))
            .getSingleOrNull();
    if (row?.original == null) {
      throw const InvalidPayloadFailure('Allegato non disponibile offline.');
    }
    return row!.original!;
  }

  @override
  Future<CircularWorkbook> readWorkbook(
    String profileId,
    String circularId,
    String attachmentId,
  ) async => readCircularWorkbook(
    await attachmentBytes(profileId, circularId, attachmentId),
  );

  @override
  Future<CircularPreferences> preferences(String profileId) async {
    final id = await database.internalProfileId(profileId);
    final row = await (database.select(
      database.circularSettings,
    )..where((t) => t.profileId.equals(id))).getSingleOrNull();
    return CircularPreferences(
      enabled: row?.enabled ?? false,
      advanceDays: row?.advanceDays ?? 3,
    );
  }

  @override
  Future<bool> setPreferences(
    String profileId,
    CircularPreferences preferences,
  ) async {
    if (preferences.advanceDays < 0 || preferences.advanceDays > 30) {
      throw ArgumentError('Anticipo non valido.');
    }
    if (preferences.enabled && !await notifications.requestPermission()) {
      return false;
    }
    final id = await database.internalProfileId(profileId);
    await database
        .into(database.circularSettings)
        .insertOnConflictUpdate(
          CircularSettingsCompanion.insert(
            profileId: id,
            enabled: Value(preferences.enabled),
            advanceDays: Value(preferences.advanceDays),
          ),
        );
    await reconcileNotifications(profileId);
    return true;
  }

  @override
  Future<void> reconcileNotifications(String profileId) async {
    final generation = _generation;
    final account = await _account(profileId);
    await _reconcileNotifications(profileId, account, generation);
  }

  Future<void> _reconcileNotifications(
    String profileId,
    String account,
    int generation,
  ) async {
    final id = await database.internalProfileId(profileId);
    final circulars = await _load(id);
    final settings = await (database.select(
      database.circularSettings,
    )..where((t) => t.profileId.equals(id))).getSingleOrNull();
    await _guard(profileId, account, generation);
    if (generation != _generation) throw const SessionExpiredFailure();
    final ledger = await notifications.reconcile(
      profileId: profileId,
      events: [for (final c in circulars) ...c.events],
      preferences: CircularPreferences(
        enabled: settings?.enabled ?? false,
        advanceDays: settings?.advanceDays ?? 3,
      ),
      ledger: settings?.notificationLedger ?? '{}',
    );
    await _guard(profileId, account, generation);
    await database
        .into(database.circularSettings)
        .insertOnConflictUpdate(
          CircularSettingsCompanion.insert(
            profileId: id,
            notificationLedger: Value(ledger),
          ),
        );
  }

  @override
  Future<void> suspend() async {
    _generation++;
    _pending = null;
    _token.cancel();
    _token = CancelToken();
    await notifications.cancel();
  }
}

const _confirmedDatePrefix = 'local-date:';

String _confirmedDateId(String? revision, String eventId) =>
    '$_confirmedDatePrefix$revision:$eventId';

CircularEvent _applyLocalDate(CircularEvent event, DateTime? date) =>
    date != null && event.needsReview && !event.cancelled
    ? event.withConfirmedDate(date)
    : event;

List<CircularPage> _pages(String encoded) =>
    (jsonDecode(encoded) as List<Object?>).map((value) {
      final page = value! as Map<String, Object?>;
      return CircularPage(
        number: page['number']! as int,
        text: page['text']! as String,
        ocr: page['ocr'] == true,
        label: page['label'] as String?,
      );
    }).toList();

String _encodeEvent(CircularEvent event) => jsonEncode({
  'id': event.id,
  'circularId': event.circularId,
  'description': event.description,
  'evidence': event.evidence,
  'topic': event.topic.name,
  'startsAt': event.startsAt?.toIso8601String(),
  'endsAt': event.endsAt?.toIso8601String(),
  'hasTime': event.hasTime,
  'needsReview': event.needsReview,
  'cancelled': event.cancelled,
  'attachmentId': event.attachmentId,
  'page': event.page,
});
CircularEvent _decodeEvent(String encoded) {
  final value = jsonDecode(encoded) as Map<String, Object?>;
  return CircularEvent(
    id: value['id']! as String,
    circularId: value['circularId']! as String,
    description: value['description']! as String,
    evidence: value['evidence']! as String,
    topic: CircularTopic.values.byName(value['topic']! as String),
    startsAt: value['startsAt'] == null
        ? null
        : DateTime.parse(value['startsAt']! as String),
    endsAt: value['endsAt'] == null
        ? null
        : DateTime.parse(value['endsAt']! as String),
    hasTime: value['hasTime'] == true,
    needsReview: value['needsReview'] == true,
    cancelled: value['cancelled'] == true,
    attachmentId: value['attachmentId'] as String?,
    page: value['page'] as int?,
  );
}
