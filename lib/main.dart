import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import 'app.dart';
import 'data/database.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The database lives in the app's private databases folder. App updates keep
  // it, and schema upgrades only migrate (see AppDatabase.open).
  final path = p.join(await getDatabasesPath(), 'wajad_cost.db');
  final db = await AppDatabase.open(path);
  final state = AppState(db);
  await state.load();
  runApp(ChangeNotifierProvider<AppState>.value(
    value: state,
    child: const WajadApp(),
  ));
}
