import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:diarioup/diarioup.dart';
import 'package:diarioup/src/domain/circulars/circular.dart';
import 'package:diarioup/src/data/circulars/circular_repository.dart';
import 'package:diarioup/src/data/circulars/circular_source.dart';
import 'package:diarioup/src/data/circulars/circular_notifications.dart';
import 'package:diarioup/src/data/database/app_database.dart'
    show CircularFilesCompanion;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:diarioup/src/presentation/pages/circulars_page.dart';
import 'package:diarioup/src/presentation/l10n/circular_copy.dart';
import 'package:diarioup/src/presentation/providers/circular_providers.dart';
import '../../support/fakes.dart';
import '../../support/circular_workbook_fixture.dart';
import '../../support/circular_document_fixture.dart';

const first = Circular(
  id: 'board:first',
  title: 'Autorizzazione gita del 15 marzo',
  body: 'Compilare il modulo.',
  revision: 'r1',
);
const second = Circular(
  id: 'board:second',
  title: 'Avvisi di marzo',
  body: 'Leggere gli allegati.',
  revision: 'r1',
  attachments: [
    CircularAttachment(id: 'file-1', name: 'originale.pdf', revision: 'r1'),
    CircularAttachment(id: 'file-2', name: 'secondo.pdf', revision: 'r1'),
  ],
);
final pdfBytes = Uint8List.fromList(
  utf8.encode('%PDF-1.4\n% synthetic transport fixture\n%%EOF'),
);

final class FakeCircularSource implements CircularSource {
  List<Circular> records = [first, second];
  int downloads = 0;
  bool offline = false;
  Uint8List? bytes;
  Completer<void>? hold;
  @override
  Future<List<Circular>> fetch(String profile, bool studentBoard) async {
    if (offline) throw const NetworkFailure();
    return studentBoard ? [] : records;
  }

  @override
  Future<Uint8List> download(
    String profile,
    Circular circular,
    CircularAttachment attachment,
    CancelToken token,
  ) async {
    downloads++;
    await hold?.future;
    if (offline) throw const NetworkFailure();
    return bytes ?? pdfBytes;
  }
}

final class FakePdfEngine implements CircularPdfEngine {
  bool extractionFails = false;
  File? temporaryFile;

  @override
  Future<void> clearTemporaryFiles() async {
    final file = temporaryFile;
    if (file != null && await file.exists()) await file.delete();
  }

  @override
  Future<List<CircularPage>> extract(Uint8List bytes) async {
    if (extractionFails) throw const FormatException();
    return const [
      CircularPage(
        number: 1,
        text: 'Attività: gita al museo. Pagamento quota entro 15 gennaio 2027.',
      ),
    ];
  }

  @override
  Future<Uint8List> render(Uint8List bytes, int page) async => Uint8List(0);
  @override
  Future<CircularPage> recognizeImage(Uint8List bytes) async =>
      const CircularPage(number: 1, text: 'Attività scolastica', ocr: true);
  @override
  Future<Uint8List> previewImage(Uint8List bytes) async => bytes;
  @override
  Future<bool> saveCopy(Uint8List bytes, String name) async => true;
}

final class FakeCircularNotifications implements CircularNotifications {
  bool granted = true;
  int cancellations = 0;
  List<CircularEvent> events = [];
  CircularPreferences preferences = const CircularPreferences();
  @override
  Future<bool> requestPermission() async => granted;
  @override
  Future<void> cancel() async {
    cancellations++;
  }

  @override
  Future<String> reconcile({
    required String profileId,
    required List<CircularEvent> events,
    required CircularPreferences preferences,
    required String ledger,
  }) async {
    this.events = events;
    this.preferences = preferences;
    return ledger;
  }
}

Future<void> addProfile(AppDatabase db) => db.storeProfiles(const [
  StudentProfile(
    sourceProfileId: 'profile-1',
    displayLabel: 'Sintetico',
    schoolMinistryCode: 'TEST0000',
    academicYear: '2026/2027',
  ),
]);
LocalCircularRepository makeRepository(
  AppDatabase db,
  FakeCircularSource source,
  MemorySessionStore sessions,
  FakeCircularNotifications notifications, {
  CircularPdfEngine? engine,
  DateTime Function()? now,
}) => LocalCircularRepository(
  database: db,
  source: source,
  sessions: sessions,
  pdf: engine ?? FakePdfEngine(),
  notifications: notifications,
  now: now,
);
MemorySessionStore activeSession() => MemorySessionStore(
  testSession(
    expiresAt: DateTime.utc(2030),
  ).copyWith(activeProfileId: 'profile-1'),
);

AppDatabase openEncryptedArchive(File file, String key) => AppDatabase(
  NativeDatabase.createInBackground(
    file,
    setup: (database) => configureEncryptedDatabase(database, key: key),
  ),
);

void main() {
  test(
    'aggiorna un DOCX non supportato e lo rende leggibile e ricercabile',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await addProfile(db);
      final profileId = await db.internalProfileId('profile-1');
      const notice = Circular(
        id: 'notice-docx',
        title: 'Indicazioni per gli studenti',
        body: 'Vedere il documento.',
        category: 'Comunicazioni',
        revision: 'r1',
        attachments: [
          CircularAttachment(
            id: 'word',
            revision: 'r1',
            name: 'laboratorio.DOCX',
          ),
        ],
      );
      await db
          .into(db.circularFiles)
          .insert(
            CircularFilesCompanion.insert(
              profileId: profileId,
              circularId: notice.id,
              sourceId: 'word',
              name: notice.attachments.single.name,
              revision: 'r1',
              status: 'unsupported',
            ),
          );
      final source = FakeCircularSource()
        ..records = [notice]
        ..bytes = circularDocxFixture();
      final repo = makeRepository(
        db,
        source,
        activeSession(),
        FakeCircularNotifications(),
      );
      await repo.synchronize('profile-1');
      final archived = (await repo.watch('profile-1').first).single;
      final file = archived.attachments.single;
      expect(archived.category, 'Comunicazioni');
      expect(archived.topics, contains(CircularTopic.payment));
      expect(file.status, AttachmentStatus.indexed);
      expect(file.pages.single.text, contains('Materiali · Kit botanico'));
      expect(file.pages.single.text, contains('Comunicazioni laboratorio'));
      expect(file.pages.single.text, isNot(contains('Testo rimosso')));
      final hit = (await repo.search('profile-1', 'botanico')).single;
      expect(hit.attachmentId, file.id);
      expect(hit.page, 1);
      source.offline = true;
      expect(
        await repo.attachmentBytes('profile-1', notice.id, file.id),
        orderedEquals(source.bytes!),
      );
      expect(source.downloads, 1);
    },
  );

  test(
    'ZIP mostra i contenuti compatibili, ignora i file annidati e indicizza il testo ODT',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await addProfile(db);
      const notice = Circular(
        id: 'notice-zip',
        title: 'Variazioni della settimana',
        body: 'Leggere il fascicolo.',
        revision: 'r1',
        attachments: [
          CircularAttachment(id: 'pack', revision: 'r1', name: 'fascicolo.zip'),
        ],
      );
      final source = FakeCircularSource()
        ..records = [notice]
        ..bytes = circularZipFixture({
          'documenti/indicazioni.odt': circularOdtFixture(),
          'quote.docx': circularDocxFixture(),
          'recapiti.csv': 'segreteria,ingresso',
          'annidato.zip': circularZipFixture({'segreto.txt': 'invisibile'}),
        });
      final repo = makeRepository(
        db,
        source,
        activeSession(),
        FakeCircularNotifications(),
      );
      await repo.synchronize('profile-1');
      final file =
          (await repo.watch('profile-1').first).single.attachments.single;
      expect(file.pages.map((page) => page.label), [
        'indicazioni.odt',
        'quote.docx',
        'recapiti.csv',
        'annidato.zip',
      ]);
      expect(file.pages.first.text, contains('Ritrovo in biblioteca'));
      expect(file.pages.last.text, isEmpty);
      expect((await repo.search('profile-1', 'biblioteca')).single.page, 1);
      expect((await repo.search('profile-1', 'segreteria')).single.page, 3);
      expect(await repo.search('profile-1', 'invisibile'), isEmpty);
    },
  );

  test(
    'scarica e indicizza XLSX già classificato come non supportato e lo riapre offline',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await addProfile(db);
      final profileId = await db.internalProfileId('profile-1');
      const notice = Circular(
        id: 'notice-xlsx',
        title: 'Indicazioni per gli studenti',
        body: 'Vedere il prospetto.',
        category: 'Comunicazioni',
        revision: 'r1',
        attachments: [
          CircularAttachment(
            id: 'sheet',
            revision: 'r1',
            name: 'prospetto.XLSX',
          ),
        ],
      );
      await db
          .into(db.circularFiles)
          .insert(
            CircularFilesCompanion.insert(
              profileId: profileId,
              circularId: notice.id,
              sourceId: 'sheet',
              name: notice.attachments.single.name,
              revision: 'r1',
              status: 'unsupported',
            ),
          );
      final source = FakeCircularSource()
        ..records = [notice]
        ..bytes = circularWorkbookFixture();
      final repo = makeRepository(
        db,
        source,
        activeSession(),
        FakeCircularNotifications(),
      );
      await repo.synchronize('profile-1');
      expect(source.downloads, 1);
      final archived = (await repo.watch('profile-1').first).single;
      expect(archived.category, 'Comunicazioni');
      expect(archived.topics, contains(CircularTopic.payment));
      expect(archived.attachments.single.status, AttachmentStatus.indexed);
      final hit = (await repo.search('profile-1', 'didattico')).single;
      expect(hit.attachmentId, 'sheet');
      expect(hit.page, 1);
      source.offline = true;
      final workbook = await repo.readWorkbook('profile-1', notice.id, 'sheet');
      expect(workbook.map((sheet) => sheet.name), ['Quote', 'Orari']);
      expect(workbook.first.rows.single.number, 3);
      expect(
        workbook.first.rows.single.cells[0],
        'Pagamento quota laboratorio',
      );
      expect(workbook.first.rows.single.cells[2], 'Materiale didattico');
      expect(workbook.first.rows.single.cells[3], '16/12/2026');
      expect(workbook.last.rows.single.cells, {1: '5', 2: 'VERO'});
      expect(source.downloads, 1);
    },
  );

  testWidgets('Recenti azzera la categoria selezionata in Argomento', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const records = [
      Circular(
        id: 'new',
        title: 'Prima circolare',
        body: '',
        revision: 'r1',
        category: 'Famiglie',
        topics: [CircularTopic.payment],
      ),
      Circular(
        id: 'old',
        title: 'Seconda circolare',
        body: '',
        revision: 'r1',
        category: 'Scuola',
        topics: [CircularTopic.other],
      ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          circularsProvider(
            'profile-1',
          ).overrideWith((_) => Stream.value(records)),
          circularSyncProvider('profile-1').overrideWith((_) async {}),
        ],
        child: const MaterialApp(
          home: Scaffold(body: CircularsPage(profileId: 'profile-1')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(SegmentedButton<int>),
        matching: find.text(CircularCopy.topics),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(CircularCopy.category));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scuola'));
    await tester.pumpAndSettle();
    expect(find.text('Altro (1)'), findsOneWidget);
    expect(find.text('Pagamenti e scadenze (1)'), findsNothing);
    await tester.tap(find.text(CircularCopy.chronological));
    await tester.pumpAndSettle();
    expect(find.text('Prima circolare'), findsOneWidget);
    expect(find.text('Seconda circolare'), findsOneWidget);
  });

  testWidgets('Date da verificare offre la data e la conferma di rimozione', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final review = Circular(
      id: 'notice',
      title: 'Circolare sintetica',
      body: 'Pagamento quota',
      revision: 'r1',
      events: const [
        CircularEvent(
          id: 'review',
          circularId: 'notice',
          description: 'Pagamento',
          evidence: 'Pagamento quota entro 15 gennaio',
          topic: CircularTopic.payment,
          needsReview: true,
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CircularCalendar(
                circulars: [review],
                profileId: 'profile-1',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text(CircularCopy.reviewCount(1)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CircularCopy.confirmDate));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CircularCopy.deleteOnDevice));
    await tester.pumpAndSettle();
    expect(find.text(CircularCopy.confirmLocalDeletion(1)), findsOneWidget);
    await tester.tap(find.text(CircularCopy.cancel));
    await tester.pumpAndSettle();
    expect(find.text(review.title), findsOneWidget);
  });

  testWidgets('il pannello notifiche scorre sopra gli inset Android', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 340);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 40);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 40);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = makeRepository(
      db,
      FakeCircularSource(),
      activeSession(),
      FakeCircularNotifications(),
    );
    await tester.runAsync(() => addProfile(db));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          circularRepositoryProvider.overrideWith((ref) async => repo),
          circularsProvider(
            'profile-1',
          ).overrideWith((ref) => Stream.value([])),
          circularSyncProvider('profile-1').overrideWith((ref) async {}),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.6)),
            child: child!,
          ),
          home: const Scaffold(
            body: SafeArea(child: CircularsPage(profileId: 'profile-1')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(CircularCopy.topics), findsWidgets);
    await tester.runAsync(
      () => tester.tap(find.byTooltip(CircularCopy.notificationTitle)),
    );
    await tester.pumpAndSettle();
    final sheet = find.byType(SingleChildScrollView);
    expect(sheet, findsOneWidget);
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: sheet, matching: find.byType(Scrollable)),
    );
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.text(CircularCopy.sameDay)).dy,
      lessThan(300),
    );
    expect(tester.getBottomLeft(find.byType(Slider)).dy, lessThan(300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Scaduti richiede conferma per selezione e rimozione totale', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = makeRepository(
      db,
      FakeCircularSource(),
      activeSession(),
      FakeCircularNotifications(),
      now: () => DateTime.utc(2027, 1, 20),
    );
    final archive = await tester.runAsync(() async {
      await addProfile(db);
      await repo.synchronize('profile-1');
      return repo.watch('profile-1').first;
    });
    final dated = archive!.firstWhere((c) => c.id == second.id);
    final expired = Circular(
      id: dated.id,
      title: dated.title,
      body: dated.body,
      revision: dated.revision,
      attachments: dated.attachments,
      events: [
        CircularEvent(
          id: 'expired',
          circularId: dated.id,
          description: '',
          evidence: '',
          topic: CircularTopic.payment,
          startsAt: DateTime.utc(2001, 1, 20),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          circularRepositoryProvider.overrideWith((ref) async => repo),
          circularsProvider(
            'profile-1',
          ).overrideWith((ref) => Stream.value([first, expired])),
          circularSyncProvider('profile-1').overrideWith((ref) async {}),
        ],
        child: const MaterialApp(
          home: Scaffold(body: CircularsPage(profileId: 'profile-1')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(CircularCopy.expired));
    await tester.pumpAndSettle();
    expect(find.text(first.title), findsNothing);
    expect(find.byType(CheckboxListTile), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CircularCopy.deleteSelected));
    await tester.pumpAndSettle();
    expect(find.text(CircularCopy.confirmLocalDeletion(1)), findsOneWidget);
    await tester.tap(find.text(CircularCopy.cancel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CircularCopy.deleteAllExpired));
    await tester.pumpAndSettle();
    expect(find.text(CircularCopy.confirmLocalDeletion(1)), findsOneWidget);
    await tester.tap(find.text(CircularCopy.cancel));
    await tester.pumpAndSettle();
    expect(find.text(second.title), findsOneWidget);
  });

  testWidgets(
    'la ricerca da Circolari mostra un risultato presente solo nel PDF',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = makeRepository(
        db,
        FakeCircularSource(),
        activeSession(),
        FakeCircularNotifications(),
      );
      final archive = await tester.runAsync(() async {
        await addProfile(db);
        await repo.synchronize('profile-1');
        return repo.watch('profile-1').first;
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            circularRepositoryProvider.overrideWith((ref) async => repo),
            circularsProvider(
              'profile-1',
            ).overrideWith((ref) => Stream.value(archive!)),
            circularSyncProvider('profile-1').overrideWith((ref) async {}),
          ],
          child: const MaterialApp(
            home: Scaffold(body: CircularsPage(profileId: 'profile-1')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'attivita');
      await tester.pump();
      await tester.runAsync(() async {
        // The SQLite result is delivered outside the widget test's fake clock.
        final scope = ProviderScope.containerOf(
          tester.element(find.byType(CircularsPage)),
        );
        await scope.read(
          circularSearchProvider((
            profileId: 'profile-1',
            query: 'attivita',
          )).future,
        );
      });
      await tester.pumpAndSettle();
      expect(find.text('Avvisi di marzo'), findsOneWidget);
      expect(find.text('Autorizzazione gita del 15 marzo'), findsNothing);
      expect(find.textContaining('· pagina 1'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'inesistente');
      await tester.pump();
      await tester.tap(find.text('Calendario'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Vai a '), findsOneWidget);
    },
  );
  test(
    'un errore di estrazione conserva gli originali e il retry non li riscarica',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await addProfile(db);
      final source = FakeCircularSource();
      final engine = FakePdfEngine()..extractionFails = true;
      final repo = makeRepository(
        db,
        source,
        activeSession(),
        FakeCircularNotifications(),
        engine: engine,
      );

      await repo.synchronize('profile-1');
      final archived = (await repo.watch('profile-1').first).firstWhere(
        (circular) => circular.id == second.id,
      );
      expect(
        archived.attachments.map((file) => file.status),
        everyElement(AttachmentStatus.unreadable),
      );
      expect(
        await repo.attachmentBytes('profile-1', second.id, 'file-1'),
        orderedEquals(pdfBytes),
      );
      expect(await repo.search('profile-1', 'attivita'), isEmpty);

      source.offline = true;
      engine.extractionFails = false;
      await expectLater(
        repo.retryAttachments('profile-1'),
        throwsA(isA<NetworkFailure>()),
      );
      expect(source.downloads, 2);
      expect((await repo.search('profile-1', 'attivita')).single.page, 1);
    },
  );
  test(
    'ricerca negli allegati resta disponibile se FTS è vuoto o non interrogabile',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await addProfile(db);
      final repo = makeRepository(
        db,
        FakeCircularSource(),
        activeSession(),
        FakeCircularNotifications(),
      );
      await repo.synchronize('profile-1');
      await db.customStatement('DELETE FROM circular_search');
      final restored = await repo.search('profile-1', 'gita');
      expect(restored.length, 2);
      expect(restored.first.circular.id, first.id);
      expect(restored.last.attachmentId, isNotNull);
      await db.customStatement('DROP TABLE circular_search');
      expect((await repo.search('profile-1', 'attivita')).single.page, 1);
      final diagnostics = await db.watchRecentDiagnosticEvents().first;
      expect(
        diagnostics
            .where((e) => e.code == DiagnosticCode.circularSearchFallback)
            .length,
        1,
      );
    },
  );
  test(
    'pipeline automatico, FTS5, rilevanza, accenti, deduplica e isolamento profili',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await addProfile(db);
      final source = FakeCircularSource();
      final sessions = activeSession();
      final notifications = FakeCircularNotifications();
      final repo = makeRepository(db, source, sessions, notifications);
      await repo.synchronize('profile-1');
      expect(source.downloads, 2);
      final records = await repo.watch('profile-1').first;
      expect(records.length, 2);
      expect(
        records.last.attachments.every(
          (a) => a.status == AttachmentStatus.indexed,
        ),
        isTrue,
      );
      final hits = await repo.search('profile-1', 'gita');
      expect(hits.length, 2);
      expect(hits.first.circular.id, first.id);
      expect(hits.last.attachmentName, isNotNull);
      expect(hits.last.page, 1);
      expect(
        (await repo.search('profile-1', 'attivita')).single.circular.id,
        second.id,
      );
      expect(await repo.search('profile-1', '"*() OR - ?'), isEmpty);
      expect(
        records.last.topics,
        containsAll([CircularTopic.trip, CircularTopic.payment]),
      );
      expect(records.last.events.length, 1);
      await repo.setRead('profile-1', second.id, true);
      await repo.setSaved('profile-1', second.id, true);
      await repo.synchronize('profile-1');
      expect(source.downloads, 2);
      final persisted = (await repo.watch('profile-1').first).last;
      expect(persisted.read, isTrue);
      expect(persisted.saved, isTrue);
      expect(
        await repo.attachmentBytes('profile-1', second.id, 'file-1'),
        orderedEquals(pdfBytes),
      );
      source.records = [];
      await repo.synchronize('profile-1');
      expect((await repo.watch('profile-1').first).length, 2);
      source.offline = true;
      await expectLater(
        repo.synchronize('profile-1'),
        throwsA(isA<NetworkFailure>()),
      );
      expect((await repo.search('profile-1', 'gita')).length, 2);
    },
  );
  test('PDF e indice persistono dopo riavvio del database', () async {
    final directory = await Directory.systemTemp.createTemp('circular-test');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/archive.sqlite');
    final random = Random.secure();
    final key = base64UrlEncode(List.generate(32, (_) => random.nextInt(256)));
    var db = AppDatabase(
      NativeDatabase.createInBackground(
        file,
        setup: (database) => configureEncryptedDatabase(database, key: key),
      ),
    );
    await addProfile(db);
    final source = FakeCircularSource();
    final sessions = activeSession();
    final notifications = FakeCircularNotifications();
    var repo = makeRepository(db, source, sessions, notifications);
    await repo.synchronize('profile-1');
    await db.close();
    db = AppDatabase(
      NativeDatabase.createInBackground(
        file,
        setup: (database) => configureEncryptedDatabase(database, key: key),
      ),
    );
    addTearDown(db.close);
    repo = makeRepository(db, source, sessions, notifications);
    expect((await repo.search('profile-1', 'attivita')).single.page, 1);
    expect(
      await repo.attachmentBytes('profile-1', second.id, 'file-1'),
      orderedEquals(pdfBytes),
    );
  });

  test(
    'rimozione selettiva e totale libera i PDF e salta le revisioni eliminate',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'expired-circular-test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/archive.sqlite');
      final temporaryFile = await File(
        '${directory.path}/circular_pdf_test.pdf',
      ).writeAsBytes(pdfBytes);
      final random = Random.secure();
      final key = base64UrlEncode(
        List.generate(32, (_) => random.nextInt(256)),
      );
      var db = openEncryptedArchive(file, key);
      addTearDown(() => db.close());
      await addProfile(db);
      await db.createManualHomework(
        const ManualHomeworkInput(
          profileId: 'profile-1',
          text: 'Compito Agenda',
        ),
      );
      const otherExpired = Circular(
        id: 'board:old',
        title: 'Pagamento quota',
        body: 'Pagamento quota entro 12 gennaio 2027.',
        revision: 'r1',
      );
      const anotherExpired = Circular(
        id: 'board:older',
        title: 'Pagamento precedente',
        body: 'Pagamento quota entro 10 gennaio 2027.',
        revision: 'r1',
      );
      const future = Circular(
        id: 'board:future',
        title: 'Promemoria successivo',
        body: 'Pagamento quota entro 30 gennaio 2027.',
        revision: 'r1',
      );
      final source = FakeCircularSource()
        ..records = [first, second, otherExpired, anotherExpired, future]
        ..bytes = (Uint8List(512 * 1024)
          ..setRange(0, pdfBytes.length, pdfBytes));
      final sessions = activeSession();
      final notifications = FakeCircularNotifications();
      final engine = FakePdfEngine()..temporaryFile = temporaryFile;
      LocalCircularRepository repository() => makeRepository(
        db,
        source,
        sessions,
        notifications,
        engine: engine,
        now: () => DateTime.utc(2027, 1, 20),
      );
      CircularDeletionTarget target(Circular c) =>
          (id: c.id, revision: c.archiveRevision);
      var repo = repository();
      await repo.synchronize('profile-1');
      await repo.setSaved('profile-1', second.id, true);
      expect(
        await repo.attachmentBytes('profile-1', second.id, 'file-1'),
        hasLength(source.bytes!.length),
      );
      final before = await file.length();
      expect(await repo.deleteExpired('profile-1', {target(second)}), 1);
      expect(await temporaryFile.exists(), isFalse);
      expect(await file.length(), lessThan(before));
      expect(
        await file.openRead(0, 15).first,
        isNot(orderedEquals(utf8.encode('SQLite format 3'))),
      );
      expect(await db.select(db.circularFiles).get(), isEmpty);
      expect(await db.select(db.circularLocalStates).get(), isEmpty);
      expect(
        (await db.select(db.circularCalendarEvents).get()).map(
          (e) => e.circularId,
        ),
        isNot(contains(second.id)),
      );
      expect(await repo.search('profile-1', 'attivita'), isEmpty);
      expect(
        (await db.select(db.circularDeletionMarkers).get()).single.sourceId,
        second.id,
      );
      expect(
        (await repo.watch('profile-1').first).map((c) => c.id),
        contains(otherExpired.id),
      );
      expect(
        (await db.watchAgenda('profile-1').first).single.text,
        'Compito Agenda',
      );

      await db.close();
      db = openEncryptedArchive(file, key);
      repo = repository();
      await repo.synchronize('profile-1');
      expect(source.downloads, 2);
      expect(
        (await repo.watch('profile-1').first).map((c) => c.id),
        isNot(contains(second.id)),
      );
      expect(
        await repo.deleteExpired('profile-1', {
          target(otherExpired),
          target(anotherExpired),
          target(future),
          target(first),
        }),
        2,
      );
      expect(
        (await repo.watch('profile-1').first).map((c) => c.id),
        unorderedEquals([first.id, future.id]),
      );
      await repo.synchronize('profile-1');
      expect(
        (await repo.watch('profile-1').first).map((c) => c.id),
        unorderedEquals([first.id, future.id]),
      );

      const corrected = Circular(
        id: 'board:second',
        title: 'Avvisi di marzo',
        body: 'Leggere gli allegati.',
        revision: 'r1',
        attachments: [
          CircularAttachment(
            id: 'file-1',
            name: 'originale.pdf',
            revision: 'r2',
          ),
        ],
      );
      source.records = [first, corrected, otherExpired, anotherExpired, future];
      await repo.synchronize('profile-1');
      expect(source.downloads, 3);
      expect(await repo.deleteExpired('profile-1', {target(second)}), 0);
      expect(
        (await repo.search('profile-1', 'attivita')).single.circular.id,
        second.id,
      );
    },
  );
  test(
    'data confermata sopravvive al sync e una circolare incerta si può rimuovere',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'review-circular-test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/archive.sqlite');
      final random = Random.secure();
      final key = base64UrlEncode(
        List.generate(32, (_) => random.nextInt(256)),
      );
      var db = openEncryptedArchive(file, key);
      addTearDown(() => db.close());
      await addProfile(db);
      const toDate = Circular(
        id: 'board:date',
        title: 'Pagamento quota',
        body: 'Versare quota entro 15 gennaio.',
        revision: 'r1',
      );
      const toDelete = Circular(
        id: 'board:remove',
        title: 'Pagamento quota con allegato',
        body: 'Versare quota entro 25 gennaio.',
        revision: 'r1',
        attachments: [
          CircularAttachment(id: 'file', name: 'allegato.pdf', revision: 'r1'),
        ],
      );
      final source = FakeCircularSource()..records = [toDate, toDelete];
      final sessions = activeSession();
      final notifications = FakeCircularNotifications();
      LocalCircularRepository repository() =>
          makeRepository(db, source, sessions, notifications);
      CircularDeletionTarget target(Circular c) =>
          (id: c.id, revision: c.archiveRevision);
      var repo = repository();
      await repo.synchronize('profile-1');
      final archive = await repo.watch('profile-1').first;
      final rawDate = archive
          .firstWhere((c) => c.id == toDate.id)
          .datesToReview
          .single;
      await repo.confirmDate(
        'profile-1',
        target(toDate),
        rawDate.id,
        const SchoolDate(2027, 1, 25),
      );
      expect(
        notifications.events.where((e) => e.confirmedLocally).single.startsAt,
        DateTime.utc(2027, 1, 25),
      );
      expect(await repo.deletePendingReview('profile-1', target(toDate)), 0);
      expect(await repo.deletePendingReview('profile-1', target(toDelete)), 1);
      expect(await db.select(db.circularFiles).get(), isEmpty);

      await db.close();
      db = openEncryptedArchive(file, key);
      repo = repository();
      await repo.synchronize('profile-1');
      expect(source.downloads, 1);
      final confirmed = (await repo.watch('profile-1').first).single;
      expect(confirmed.datesToReview, isEmpty);
      expect(confirmed.events.single.confirmedLocally, isTrue);
      expect(confirmed.events.single.startsAt, DateTime.utc(2027, 1, 25));

      source.records = const [
        Circular(
          id: 'board:date',
          title: 'Pagamento quota',
          body: 'Versare quota entro 15 gennaio.',
          revision: 'r2',
        ),
      ];
      await repo.synchronize('profile-1');
      final revised = (await repo.watch('profile-1').first).single;
      expect(revised.datesToReview, hasLength(1));
      expect(revised.events.single.confirmedLocally, isFalse);
    },
  );
  test('logout durante download scarta il risultato tardivo', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await addProfile(db);
    final source = FakeCircularSource()..hold = Completer<void>();
    final sessions = activeSession();
    final notifications = FakeCircularNotifications();
    final repo = makeRepository(db, source, sessions, notifications);
    final sync = repo.synchronize('profile-1');
    final expectation = expectLater(
      sync,
      throwsA(isA<SessionExpiredFailure>()),
    );
    while (source.downloads == 0) {
      await Future<void>.delayed(Duration.zero);
    }
    await repo.suspend();
    await sessions.clear();
    source.hold!.complete();
    await expectation;
    expect(
      (await db.select(db.circularFiles).get()).every(
        (f) => f.original == null,
      ),
      isTrue,
    );
  });
  test(
    'un interruttore globale, permesso negato e anticipo persistente',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await addProfile(db);
      final notifications = FakeCircularNotifications()..granted = false;
      final repo = makeRepository(
        db,
        FakeCircularSource(),
        activeSession(),
        notifications,
      );
      expect((await repo.preferences('profile-1')).enabled, isFalse);
      expect(
        await repo.setPreferences(
          'profile-1',
          const CircularPreferences(enabled: true),
        ),
        isFalse,
      );
      notifications.granted = true;
      await repo.synchronize('profile-1');
      expect(
        await repo.setPreferences(
          'profile-1',
          const CircularPreferences(enabled: true, advanceDays: 0),
        ),
        isTrue,
      );
      expect(notifications.preferences.enabled, isTrue);
      expect(notifications.events.length, 1);
      expect((await repo.preferences('profile-1')).advanceDays, 0);
      await repo.setPreferences(
        'profile-1',
        const CircularPreferences(enabled: false, advanceDays: 0),
      );
      expect(notifications.preferences.enabled, isFalse);
    },
  );
}
