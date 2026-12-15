import 'package:drift/native.dart';
import 'package:field_notes/data/database.dart';
import 'package:field_notes/data/local_journal.dart';
import 'package:field_notes/ui/journal_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Notebook db;
  late LocalJournal repo;

  setUp(() {
    db = Notebook(NativeDatabase.memory());
    repo = LocalJournal(db);
  });
  tearDown(() => db.close());

  for (final keepLocal in [true, false]) {
    final choice = keepLocal ? 'local' : 'remote';
    test(
      'stale $choice choice preserves both edits until reconfirmed',
      () async {
        final cubit = JournalCubit(repo);
        addTearDown(cubit.close);
        await cubit.refresh();
        await cubit.edit(0, 'draft');
        await cubit.simulate(0);
        await cubit.connect(true);
        final shown = cubit.state.entries.first;
        expect((shown.version, shown.incomingVersion), (1, 2));

        // The replica changes while the user is still looking at version 2.
        await repo.simulateEdit(0);
        final before = (await repo.read()).first;
        expect(before.incomingVersion, 3);
        expect(before.incoming, isNot(shown.incoming));
        await cubit.resolve(shown, keepLocal);

        final fresh = cubit.state.entries.first;
        expect(fresh, before);
        expect((fresh.body, fresh.pending, fresh.version), ('draft', true, 1));
        expect((await repo.read()).first, before);
        expect((await db.select(db.outbox).getSingle()).noteId, 0);
        expect(cubit.state.error, isNotNull);
        expect(cubit.state.busy, isFalse);

        await cubit.resolve(fresh, keepLocal);
        expect(cubit.state.error, isNull);
        final saved = cubit.state.entries.first;
        expect(saved.body, keepLocal ? 'draft' : before.incoming);
        expect(saved.version, keepLocal ? 4 : 3);
        expect(saved.pending, isFalse);
        expect(saved.incomingVersion, isNull);
        expect(await db.select(db.outbox).get(), isEmpty);
        final remote = (await db.select(db.replicas).get()).singleWhere(
          (r) => r.id == 0,
        );
        expect((remote.body, remote.version), (saved.body, saved.version));
        await cubit.refresh();
        expect(cubit.state.entries.first, saved);
      },
    );
  }

  test(
    'matching edits acknowledge the replica without a version bump',
    () async {
      await repo.simulateEdit(0);
      final matching = (await repo.read()).first.incoming!;
      await repo.edit(0, matching);
      expect((await repo.read()).first.pending, isTrue);
      await repo.sync();
      final note = (await repo.read()).first;
      expect((note.body, note.version, note.pending), (matching, 2, false));
      expect(note.incoming, isNull);
      expect(await db.select(db.outbox).get(), isEmpty);
    },
  );
}
