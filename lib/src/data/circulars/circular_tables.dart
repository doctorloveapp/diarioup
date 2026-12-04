import 'package:drift/drift.dart';

class CircularRecords extends Table {
  TextColumn get profileId => text()();
  TextColumn get sourceId => text()();
  TextColumn get recordJson => text()();
  TextColumn get revision => text()();
  IntColumn get publishedAt => integer().nullable()();
  BoolColumn get removed => boolean().withDefault(const Constant(false))();
  @override
  Set<Column<Object>> get primaryKey => {profileId, sourceId};
}

class CircularFiles extends Table {
  TextColumn get profileId => text()();
  TextColumn get circularId => text()();
  TextColumn get sourceId => text()();
  TextColumn get name => text()();
  TextColumn get revision => text()();
  TextColumn get status => text()();
  BlobColumn get original => blob().nullable()();
  TextColumn get pagesJson => text().withDefault(const Constant('[]'))();
  @override
  Set<Column<Object>> get primaryKey => {profileId, circularId, sourceId};
}

class CircularLocalStates extends Table {
  TextColumn get profileId => text()();
  TextColumn get circularId => text()();
  BoolColumn get isRead => boolean().withDefault(const Constant(false))();
  BoolColumn get isSaved => boolean().withDefault(const Constant(false))();
  @override
  Set<Column<Object>> get primaryKey => {profileId, circularId};
}

class CircularCalendarEvents extends Table {
  TextColumn get profileId => text()();
  TextColumn get eventId => text()();
  TextColumn get circularId => text()();
  TextColumn get eventJson => text()();
  @override
  Set<Column<Object>> get primaryKey => {profileId, eventId};
}

class CircularSettings extends Table {
  TextColumn get profileId => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(false))();
  IntColumn get advanceDays => integer().withDefault(const Constant(3))();
  TextColumn get notificationLedger =>
      text().withDefault(const Constant('{}'))();
  DateTimeColumn get lastSuccess => dateTime().nullable()();
  @override
  Set<Column<Object>> get primaryKey => {profileId};
}

class CircularDeletionMarkers extends Table {
  TextColumn get profileId => text()();
  TextColumn get sourceId => text()();
  TextColumn get revision => text()();

  @override
  Set<Column<Object>> get primaryKey => {profileId, sourceId, revision};
}
