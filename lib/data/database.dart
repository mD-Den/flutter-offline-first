import 'package:drift/drift.dart';

part 'database.g.dart';

class Notes extends Table {
  IntColumn get id => integer()();
  TextColumn get title => text()();
  TextColumn get body => text()();
  IntColumn get version => integer()();
  @override
  Set<Column> get primaryKey => {id};
}

// At most one unsent snapshot per note. The acknowledged version is in Notes.
class Outbox extends Table {
  IntColumn get noteId => integer().references(Notes, #id)();
  @override
  Set<Column> get primaryKey => {noteId};
}

// A second copy stands in for another device. No network service is required.
class Replicas extends Table {
  IntColumn get id => integer()();
  TextColumn get body => text()();
  IntColumn get version => integer()();
  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Notes, Outbox, Replicas])
class Notebook extends _$Notebook {
  Notebook(super.e);
  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (db) async {
      await db.createAll();
      const sites = ['Северная тропа', 'Смотровая площадка', 'Речной мост'];
      for (final (id, title) in sites.indexed) {
        const initial = 'Осмотр запланирован';
        await into(
          notes,
        ).insert(Note(id: id, title: title, body: initial, version: 1));
        await into(replicas).insert(Replica(id: id, body: initial, version: 1));
      }
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
