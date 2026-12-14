import 'package:drift/drift.dart';
import '../domain/journal.dart';
import 'database.dart';

class LocalJournal implements Journal {
  LocalJournal(this.db);
  final Notebook db;

  @override
  Future<List<Entry>> read() => db.transaction(() async {
    final notes = await (db.select(
      db.notes,
    )..orderBy([(n) => OrderingTerm.asc(n.id)])).get();
    final pending = (await db.select(db.outbox).get())
        .map((r) => r.noteId)
        .toSet();
    final remote = {
      for (final r in await db.select(db.replicas).get()) r.id: r,
    };
    return [
      for (final n in notes)
        (
          id: n.id,
          title: n.title,
          body: n.body,
          version: n.version,
          pending: pending.contains(n.id),
          incoming: remote[n.id]!.version > n.version
              ? remote[n.id]!.body
              : null,
          incomingVersion: remote[n.id]!.version > n.version
              ? remote[n.id]!.version
              : null,
        ),
    ];
  });

  @override
  Future<void> edit(int id, String body) => db.transaction(() async {
    final value = body.trim();
    if (value.isEmpty) throw ArgumentError('Empty note');
    final n = await (db.select(
      db.notes,
    )..where((n) => n.id.equals(id))).getSingle();
    if (n.body == value) return;
    await db.update(db.notes).replace(n.copyWith(body: value));
    await db
        .into(db.outbox)
        .insert(
          OutboxCompanion.insert(noteId: Value(id)),
          mode: InsertMode.insertOrIgnore,
        );
  });

  Future<Replica> _remote(int id) =>
      (db.select(db.replicas)..where((r) => r.id.equals(id))).getSingle();

  @override
  Future<void> simulateEdit(int id) => db.transaction(() async {
    final r = await _remote(id);
    await db
        .update(db.replicas)
        .replace(
          r.copyWith(
            body: 'Второй инспектор завершил осмотр · запись ${r.version + 1}',
            version: r.version + 1,
          ),
        );
  });

  // One SQLite transaction emulates an atomic compare-and-set on the server.
  Future<void> _commit(int id, String body, int version) async {
    await db
        .update(db.replicas)
        .replace(Replica(id: id, body: body, version: version));
    await (db.update(db.notes)..where((n) => n.id.equals(id))).write(
      NotesCompanion(body: Value(body), version: Value(version)),
    );
    await (db.delete(db.outbox)..where((o) => o.noteId.equals(id))).go();
  }

  @override
  Future<void> sync() => db.transaction(() async {
    for (final n in await read()) {
      if (n.incomingVersion != null) {
        if (!n.pending || n.body == n.incoming) {
          await _commit(n.id, n.incoming!, n.incomingVersion!);
        }
        // Unresolved conflicts stay queued. Other entries still sync.
      } else if (n.pending) {
        await _commit(n.id, n.body, n.version + 1);
      }
    }
  });

  @override
  Future<void> resolve(int id, int expectedVersion, {required bool useLocal}) =>
      db.transaction(() async {
        final n = (await read()).singleWhere((r) => r.id == id);
        if (!n.pending || n.incomingVersion != expectedVersion) {
          throw StateError('Stale conflict');
        }
        await _commit(
          id,
          useLocal ? n.body : n.incoming!,
          expectedVersion + (useLocal ? 1 : 0),
        );
      });
}
