import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'data/database.dart';
import 'data/local_journal.dart';
import 'domain/journal.dart';
import 'ui/journal_cubit.dart';
import 'ui/journal_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final root = await getApplicationSupportDirectory();
  final db = Notebook(
    NativeDatabase.createInBackground(File(p.join(root.path, 'notes.sqlite'))),
  );
  runApp(FieldNotes(LocalJournal(db)));
}

class FieldNotes extends StatelessWidget {
  const FieldNotes(this.repo, {super.key});
  final Journal repo;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Полевой журнал',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff136450)),
      scaffoldBackgroundColor: const Color(0xfff3f5ef),
    ),
    home: BlocProvider(
      create: (_) => JournalCubit(repo)..refresh(),
      child: const JournalPage(),
    ),
  );
}
