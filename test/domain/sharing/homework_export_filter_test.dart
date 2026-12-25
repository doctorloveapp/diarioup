import 'dart:typed_data';

import 'package:diarioup/diarioup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = const SchoolDate(2026, 9, 28);

  test(
    'settimane future condivide le scadenze da oggi senza data finale',
    () async {
      final generator = _CapturingPdfGenerator();
      final sharer = _CapturingFileSharer();
      final result =
          await ShareHomework(
            repository: _HomeworkRepository([
              _homework('febbraio', dueOn: const SchoolDate(2027, 2, 1)),
              _homework('ieri', dueOn: const SchoolDate(2026, 12, 24)),
              _homework(
                'oggi',
                dueOn: const SchoolDate(2026, 12, 25),
                isDone: true,
              ),
              _homework('senza scadenza'),
              _homework('gennaio', dueOn: const SchoolDate(2027, 1, 8)),
            ]),
            pdfGenerator: generator,
            fileSharer: sharer,
          )(
            profileId: 'profile-1',
            selection: HomeworkExportSelection.futureWeeks(
              const SchoolDate(2026, 12, 25),
            ),
          );
      expect(result.itemCount, 3);
      expect(generator.received.map((item) => item.id), [
        'oggi',
        'gennaio',
        'febbraio',
      ]);
      expect(sharer.fileNames, ['settimane_future_dal_25_12_2026.pdf']);
    },
  );

  test(
    'settimana prossima include solo il prossimo lunedi fino a domenica',
    () async {
      final selection = HomeworkExportSelection.nextWeek(
        const SchoolDate(2026, 10, 6),
      );
      expect(selection.anchorDate, const SchoolDate(2026, 10, 12));
      final generator = _CapturingPdfGenerator();
      final sharer = _CapturingFileSharer();
      await ShareHomework(
        repository: _HomeworkRepository([
          _homework('current', dueOn: const SchoolDate(2026, 10, 11)),
          _homework(
            'monday',
            dueOn: const SchoolDate(2026, 10, 12),
            isDone: true,
          ),
          _homework('sunday', dueOn: const SchoolDate(2026, 10, 18)),
          _homework('following', dueOn: const SchoolDate(2026, 10, 19)),
          _homework('missing'),
        ]),
        pdfGenerator: generator,
        fileSharer: sharer,
      )(profileId: 'profile-1', selection: selection);
      expect(generator.received.map((item) => item.id), ['monday', 'sunday']);
      expect(sharer.fileNames, ['settimana_12_10_2026_a_18_10_2026.pdf']);
    },
  );

  test(
    'il prossimo lunedi resta nella settimana successiva anche di lunedi e a fine anno',
    () {
      expect(
        HomeworkExportSelection.nextWeek(
          const SchoolDate(2026, 10, 12),
        ).anchorDate,
        const SchoolDate(2026, 10, 19),
      );
      expect(
        HomeworkExportSelection.nextWeek(
          const SchoolDate(2026, 10, 11),
        ).anchorDate,
        const SchoolDate(2026, 10, 12),
      );
      expect(
        HomeworkExportSelection.nextWeek(
          const SchoolDate(2026, 12, 31),
        ).anchorDate,
        const SchoolDate(2027, 1, 4),
      );
    },
  );

  test(
    'tutte le modalita includono i completati per condividere anche con i compagni',
    () {
      final homework = <HomeworkAgendaItem>[
        _homework(
          'pending',
          dueOn: const SchoolDate(2026, 9, 30),
          subjectId: 'math',
        ),
        _homework(
          'done',
          dueOn: const SchoolDate(2026, 9, 30),
          subjectId: 'math',
          isDone: true,
        ),
      ];

      final forWeek = HomeworkExportFilter.apply(
        homework: homework,
        selection: HomeworkExportSelection.week(monday),
      );
      final forDay = HomeworkExportFilter.apply(
        homework: homework,
        selection: HomeworkExportSelection.day(const SchoolDate(2026, 9, 30)),
      );
      final forSubject = HomeworkExportFilter.apply(
        homework: homework,
        selection: HomeworkExportSelection.subject(
          subjectId: 'math',
          subjectName: 'Matematica',
        ),
      );

      expect(forWeek.map((item) => item.id), <String>['done', 'pending']);
      expect(forDay.map((item) => item.id), <String>['done', 'pending']);
      expect(forSubject.map((item) => item.id), <String>['done', 'pending']);
    },
  );

  test('il caso d uso invia anche i completati al generatore PDF', () async {
    final generator = _CapturingPdfGenerator();
    final sharer = _CapturingFileSharer();
    final useCase = ShareHomework(
      repository: _HomeworkRepository(<HomeworkAgendaItem>[
        _homework('pending', dueOn: const SchoolDate(2026, 9, 30)),
        _homework('done', dueOn: const SchoolDate(2026, 9, 30), isDone: true),
      ]),
      pdfGenerator: generator,
      fileSharer: sharer,
      now: () => DateTime(2026, 9, 28, 18),
    );

    final result = await useCase(
      profileId: 'profile-1',
      selection: HomeworkExportSelection.week(monday),
    );

    expect(generator.received.map((item) => item.id), <String>[
      'done',
      'pending',
    ]);
    expect(sharer.callCount, 1);
    expect(result.status, HomeworkShareStatus.shared);
    expect(result.itemCount, 2);
  });

  test('genera nomi descrittivi per settimana, giorno e materia', () async {
    final sharer = _CapturingFileSharer();
    final useCase = ShareHomework(
      repository: _HomeworkRepository(<HomeworkAgendaItem>[
        _homework(
          'greek',
          dueOn: const SchoolDate(2026, 9, 29),
          subjectId: 'greek',
        ),
      ]),
      pdfGenerator: _CapturingPdfGenerator(),
      fileSharer: sharer,
      now: () => DateTime(2026, 9, 28, 18),
    );

    await useCase(
      profileId: 'profile-1',
      selection: HomeworkExportSelection.week(monday),
    );
    await useCase(
      profileId: 'profile-1',
      selection: HomeworkExportSelection.day(const SchoolDate(2026, 9, 29)),
    );
    await useCase(
      profileId: 'profile-1',
      selection: HomeworkExportSelection.subject(
        subjectId: 'greek',
        subjectName: 'Lingua e cultura greca',
      ),
    );

    expect(sharer.fileNames, <String>[
      'settimana_28_09_2026_a_04_10_2026.pdf',
      'giorno_29_09_2026.pdf',
      'materia_lingua_e_cultura_greca_intero_storico_28_09_2026.pdf',
    ]);
  });

  test('la settimana va da lunedi a domenica ed esclude le date assenti', () {
    final result = HomeworkExportFilter.apply(
      homework: <HomeworkAgendaItem>[
        _homework('monday', dueOn: const SchoolDate(2026, 9, 28)),
        _homework('sunday', dueOn: const SchoolDate(2026, 10, 4)),
        _homework('next', dueOn: const SchoolDate(2026, 10, 5)),
        _homework('missing'),
      ],
      selection: HomeworkExportSelection.week(const SchoolDate(2026, 10, 1)),
    );

    expect(result.map((item) => item.id), <String>['monday', 'sunday']);
  });

  test('il filtro materia conserva i senza scadenza e li ordina in fondo', () {
    final result = HomeworkExportFilter.apply(
      homework: <HomeworkAgendaItem>[
        _homework('without-date', subjectId: 'italian'),
        _homework(
          'dated',
          subjectId: 'italian',
          dueOn: const SchoolDate(2026, 10, 2),
        ),
        _homework('other', subjectId: 'math'),
      ],
      selection: HomeworkExportSelection.subject(
        subjectId: 'italian',
        subjectName: 'Italiano',
      ),
    );

    expect(result.map((item) => item.id), <String>['dated', 'without-date']);
  });

  test(
    'piu materie conservano tutte le date e raggruppano per materia',
    () async {
      final generator = _CapturingPdfGenerator();
      final sharer = _CapturingFileSharer();
      final source = {'italian': 'Italiano', 'math': 'Matematica'};
      final selection = HomeworkExportSelection.subjects(source);
      source.clear();
      final useCase = ShareHomework(
        repository: _HomeworkRepository([
          _homework(
            'math-past',
            subjectId: 'math',
            dueOn: const SchoolDate(2024, 1, 1),
          ),
          _homework(
            'it-future',
            subjectId: 'italian',
            dueOn: const SchoolDate(2030, 12, 31),
          ),
          _homework(
            'it-past',
            subjectId: 'italian',
            dueOn: const SchoolDate(2024, 1, 2),
          ),
          _homework(
            'it-today',
            subjectId: 'italian',
            dueOn: const SchoolDate(2026, 11, 10),
          ),
          _homework('it-undated', subjectId: 'italian'),
          _homework('it-done', subjectId: 'italian', isDone: true),
          _homework('math-done', subjectId: 'math', isDone: true),
          _homework('other', subjectId: 'history'),
          _homework('no-subject'),
        ]),
        pdfGenerator: generator,
        fileSharer: sharer,
        now: () => DateTime(2026, 11, 10),
      );
      final result = await useCase(
        profileId: 'profile-1',
        selection: selection,
      );
      expect(generator.received.map((item) => item.id), [
        'it-past',
        'it-today',
        'it-future',
        'it-done',
        'it-undated',
        'math-past',
        'math-done',
      ]);
      expect(result.itemCount, 7);
      expect(selection.subjectsById, {
        'italian': 'Italiano',
        'math': 'Matematica',
      });
      expect(sharer.fileNames, ['materie_2_intero_storico_10_11_2026.pdf']);
    },
  );

  test(
    'condivide lo storico anche se tutti i compiti selezionati sono completati',
    () async {
      final generator = _CapturingPdfGenerator();
      final sharer = _CapturingFileSharer();
      final result =
          await ShareHomework(
            repository: _HomeworkRepository([
              _homework('done', subjectId: 'math', isDone: true),
            ]),
            pdfGenerator: generator,
            fileSharer: sharer,
          )(
            profileId: 'profile-1',
            selection: HomeworkExportSelection.subjects({'math': 'Matematica'}),
          );
      expect(result.status, HomeworkShareStatus.shared);
      expect(result.itemCount, 1);
      expect(generator.received.single.id, 'done');
      expect(sharer.callCount, 1);
    },
  );

  test('la selezione vuota non esporta accidentalmente tutte le materie', () {
    expect(() => HomeworkExportSelection.subjects({}), throwsArgumentError);
  });
}

final class _HomeworkRepository implements DidupRepository {
  _HomeworkRepository(this.homework);

  final List<HomeworkAgendaItem> homework;

  @override
  Future<String?> readSchoolClassLabel({required String profileId}) async =>
      'I B';

  @override
  Stream<List<HomeworkAgendaItem>> watchHomework({required String profileId}) =>
      Stream<List<HomeworkAgendaItem>>.value(homework);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _CapturingPdfGenerator implements HomeworkPdfGenerator {
  List<HomeworkAgendaItem> received = const <HomeworkAgendaItem>[];

  @override
  Future<Uint8List> generate({
    required List<HomeworkAgendaItem> homework,
    required HomeworkExportSelection selection,
    required DateTime generatedAt,
    String? schoolClassLabel,
  }) async {
    received = homework;
    return Uint8List.fromList(<int>[37, 80, 68, 70, 45]);
  }
}

final class _CapturingFileSharer implements HomeworkFileSharer {
  var callCount = 0;
  final List<String> fileNames = <String>[];

  @override
  Future<void> sharePdf({
    required Uint8List bytes,
    required String fileName,
    ShareSheetOrigin? origin,
  }) async {
    callCount++;
    fileNames.add(fileName);
  }
}

HomeworkAgendaItem _homework(
  String id, {
  SchoolDate? dueOn,
  String? subjectId,
  bool isDone = false,
}) {
  return HomeworkAgendaItem(
    id: id,
    profileId: 'profile-1',
    text: 'Compito $id',
    subjectId: subjectId,
    subjectName: subjectId,
    dueOn: dueOn,
    isDone: isDone,
    changedAfterCompletion: false,
    requiresIdentityReview: false,
    origin: HomeworkOrigin.manual,
    updatedAt: DateTime.utc(2026, 9, 28),
  );
}
