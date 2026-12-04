import 'dart:io';

import 'package:diarioup/diarioup.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

void main() {
  test(
    'mantiene le assegnazioni quando Argo cambia scheda e separa gli altri alunni',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final repository = LocalTimetableRepository(database: database);
      StudentProfile profile(
        String id,
        String identity, {
        String year = '2026/2027',
      }) => StudentProfile(
        sourceProfileId: id,
        displayLabel: 'Nome sintetico',
        studentIdentity: identity,
        schoolMinistryCode: 'TEST0001',
        academicYear: year,
      );
      await database.storeProfiles([profile('vecchia', 'id-stabile')]);
      final cell = (await repository.watch('vecchia').first).first;
      await repository.updateCell(
        profileId: 'vecchia',
        entryId: cell.id,
        subjectName: 'Matematica',
        subjectColorValue: 0xFF4F46E5,
      );
      await database.storeProfiles([
        profile('nuova', 'id-stabile'),
        profile('omonimo', 'altro-id'),
        profile('anno-dopo', 'id-stabile', year: '2027/2028'),
      ]);
      final restored = (await repository.watch('nuova').first).first;
      expect(restored.subjectName, 'Matematica');
      expect(restored.subjectColorValue, 0xFF4F46E5);
      expect(
        (await repository.watch('omonimo').first).first.subjectName,
        isNull,
      );
      expect(
        (await repository.watch('anno-dopo').first).first.subjectName,
        isNull,
      );
      await repository.updateCell(
        profileId: 'nuova',
        entryId: restored.id,
        subjectName: 'Fisica',
        subjectColorValue: 0xFF0F766E,
      );
      expect(
        (await repository.watch('vecchia').first).first.subjectName,
        'Fisica',
      );
    },
  );

  test(
    'recupera le materie legacy su conferma e conserva le celle già aggiornate',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final repository = LocalTimetableRepository(database: database);
      await database.storeProfiles(const [
        StudentProfile(
          sourceProfileId: 'vecchia',
          displayLabel: 'Nome sintetico',
          schoolMinistryCode: 'TEST0001',
          academicYear: '2026/2027',
        ),
        StudentProfile(
          sourceProfileId: 'nuova',
          displayLabel: 'Nome sintetico',
          schoolMinistryCode: 'TEST0001',
          academicYear: '2026/2027',
          studentIdentity: 'id-stabile',
        ),
      ]);
      final old = await repository.watch('vecchia').first;
      for (final (index, subject) in ['Matematica', 'Storia'].indexed) {
        await repository.updateCell(
          profileId: 'vecchia',
          entryId: old[index].id,
          subjectName: subject,
          subjectColorValue: 0xFF4F46E5,
        );
      }
      final current = await repository.watch('nuova').first;
      await repository.updateCell(
        profileId: 'nuova',
        entryId: current[0].id,
        subjectName: 'Fisica',
        subjectColorValue: 0xFF0F766E,
      );
      expect(current[1].subjectName, isNull);
      expect(await repository.recoverableSubjects('nuova'), 1);
      expect(await repository.restoreSubjects('nuova'), 1);
      final restored = await repository.watch('nuova').first;
      expect(restored[0].subjectName, 'Fisica');
      expect(restored[1].subjectName, 'Storia');
      expect(await repository.recoverableSubjects('nuova'), 0);
    },
  );

  test('inizializza l’orario 1B e persiste materia e colore', () async {
    final directory = await Directory.systemTemp.createTemp(
      'diarioup-timetable-',
    );
    final databaseFile = File(path.join(directory.path, 'timetable.sqlite'));
    var database = AppDatabase(NativeDatabase(databaseFile));
    addTearDown(() async {
      await database.close();
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    await database.storeProfiles(const <StudentProfile>[
      StudentProfile(
        sourceProfileId: 'profile-1',
        displayLabel: 'Profilo test',
        schoolMinistryCode: 'TEST0001',
        academicYear: '2026/2027',
      ),
    ]);
    var repository = LocalTimetableRepository(database: database);

    final seeded = await repository.watch('profile-1').first;
    expect(seeded, hasLength(27));
    final tsolakis = seeded.singleWhere(
      (entry) => entry.weekday == SchoolWeekday.monday && entry.period == 2,
    );
    expect(tsolakis.professorName, 'Prof. Tsolakis');
    expect(tsolakis.subjectName, isNull);

    await repository.updateCell(
      profileId: 'profile-1',
      entryId: tsolakis.id,
      subjectName: 'Matematica',
      subjectColorValue: 0xFF4F46E5,
    );
    await database.close();

    database = AppDatabase(NativeDatabase(databaseFile));
    repository = LocalTimetableRepository(database: database);
    final restored = await repository.watch('profile-1').first;
    final configured = restored.singleWhere((entry) => entry.id == tsolakis.id);
    expect(configured.subjectName, 'Matematica');
    expect(configured.subjectColorValue, 0xFF4F46E5);
  });
}
