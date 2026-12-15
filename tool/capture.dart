// Run explicitly with flutter test tool/capture.dart to rebuild README images.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:field_notes/data/database.dart';
import 'package:field_notes/data/local_journal.dart';
import 'package:field_notes/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> loadFonts() async {
  final sdk = Platform.environment['FLUTTER_ROOT'];
  if (sdk == null) throw StateError('Set FLUTTER_ROOT to the Flutter SDK');
  final fonts = Directory('$sdk/bin/cache/artifacts/material_fonts');
  for (final (family, names) in [
    ('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']),
    ('MaterialIcons', ['MaterialIcons-Regular.otf']),
  ]) {
    final loader = FontLoader(family);
    for (final name in names) {
      final bytes = File('${fonts.path}/$name').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

void main() {
  testWidgets('capture edit, conflict and resolution', (tester) async {
    await tester.runAsync(loadFonts);
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(780, 1780);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final db = Notebook(NativeDatabase.memory());
    addTearDown(db.close);
    final frame = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(key: frame, child: FieldNotes(LocalJournal(db))),
    );
    await tester.pumpAndSettle();

    Future<void> capture(String name) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(frame),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('docs/images/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(Uint8List.sublistView(data!));
        } finally {
          image.dispose();
        }
      });
    }

    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    const note = 'После дождя тропа размыта у поворота.';
    await tap(find.text('Изменить').first);
    await tester.enterText(find.byType(TextFormField), note);
    await tap(find.text('Сохранить'));
    await tap(find.text('Второе устройство').first);
    expect(find.text('В очереди: 1'), findsOneWidget);
    await capture('offline');
    await tap(find.byType(Switch));
    expect(find.text('Конфликт версий'), findsOneWidget);
    await capture('conflict');
    await tap(find.text('Оставить мою'));
    expect(find.text('В очереди: 0'), findsOneWidget);
    expect(find.text('Версия 3 · Сохранено'), findsOneWidget);
    expect(find.text(note), findsOneWidget);
    await capture('resolved');
    await tester.pumpWidget(const SizedBox());
  });
}
