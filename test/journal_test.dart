import 'dart:io';
import 'package:drift/native.dart';
import 'package:field_notes/data/database.dart';
import 'package:field_notes/data/local_journal.dart';
import 'package:field_notes/main.dart';
import 'package:field_notes/ui/journal_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Notebook db;
  late LocalJournal repo;
  setUp(() {
    db = Notebook(NativeDatabase.memory());
    repo = LocalJournal(db);
  });
  tearDown(() async => db.close());

  test('latest offline edit wins and sync retries are idempotent', () async {
    await repo.edit(0, 'first');
    await repo.edit(0, 'second');
    expect(await db.select(db.outbox).get(), hasLength(1));
    await repo.sync();
    await repo.sync();
    final n = (await repo.read()).first;
    expect((n.body, n.pending, n.version), ('second', false, 2));
  });

  test('failure to queue rolls back the content too', () async {
    final before = await repo.read();
    await db.customStatement(
      "CREATE TRIGGER stop_insert BEFORE INSERT ON outbox BEGIN SELECT RAISE(ABORT, 'fail'); END",
    );
    await expectLater(repo.edit(0, 'new'), throwsA(anything));
    expect(await repo.read(), before);
  });

  test('pending edit survives a database restart', () async {
    final folder = await Directory.systemTemp.createTemp('field_notes_');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/notes.db');
    await db.close();
    final a = Notebook(NativeDatabase(file));
    await LocalJournal(a).edit(1, 'saved');
    await a.close();
    db = Notebook(NativeDatabase(file));
    final entry = (await LocalJournal(db).read())[1];
    expect((entry.pending, entry.body), (true, 'saved'));
  });

  test('one conflict does not block unrelated pushes and pulls', () async {
    await repo.edit(0, 'offline');
    await repo.simulateEdit(0);
    await repo.edit(1, 'update');
    await repo.simulateEdit(2);
    await repo.sync();
    final rows = await repo.read();
    expect(rows[0].pending, isTrue);
    expect(rows[0].incomingVersion, 2);
    expect(rows[1].pending, isFalse);
    expect(rows[2].version, 2);
    expect(rows[2].incoming, isNull);
    await repo.resolve(0, 2, useLocal: true);
    expect((await repo.read()).first.version, 3);
    expect((await repo.read()).first.body, 'offline');
  });

  test('stale resolution cannot overwrite a newer edit', () async {
    await repo.edit(0, 'draft');
    await repo.simulateEdit(0);
    await repo.simulateEdit(0);
    await expectLater(repo.resolve(0, 2, useLocal: true), throwsStateError);
    final current = (await repo.read()).first;
    await repo.resolve(0, 3, useLocal: false);
    final n = (await repo.read()).first;
    expect((n.body, n.version, n.pending), (current.incoming, 3, false));
  });

  test('cubit reconnect drains pending changes', () async {
    final cubit = JournalCubit(repo);
    addTearDown(cubit.close);
    await cubit.refresh();
    await cubit.edit(0, 'new');
    expect(cubit.state.entries.first.pending, isTrue);
    await cubit.connect(true);
    expect(cubit.state.entries.first.pending, isFalse);
    expect(cubit.state.error, isNull);
  });

  testWidgets('edit, reconnect and choose the other device', (tester) async {
    await tester.pumpWidget(FieldNotes(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Изменить').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'local');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('В очереди: 1'), findsOneWidget);
    await tester.tap(find.text('Второе устройство').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Конфликт версий'), findsOneWidget);
    await tester.tap(find.text('Принять другую'));
    await tester.pumpAndSettle();
    expect(find.text('В очереди: 0'), findsOneWidget);
    expect(find.text('local'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
