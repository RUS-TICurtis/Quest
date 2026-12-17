import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resolves the private sandbox SQLite file path (`<AppSupport>/databases/queststore.db`).
Future<File?> resolveQuestDatabaseFile() async {
  if (kIsWeb) return null;
  final supportDir = await getApplicationSupportDirectory();
  final dbDir = Directory(p.join(supportDir.path, 'databases'));
  if (!await dbDir.exists()) {
    await dbDir.create(recursive: true);
  }
  return File(p.join(dbDir.path, 'queststore.db'));
}

/// Opens the platform-appropriate Drift [QueryExecutor]:
/// - Web: `driftDatabase(name: 'queststore')`
/// - Android / iOS / Windows / macOS / Linux: `NativeDatabase.createInBackground`
///   at `<AppSupport>/databases/queststore.db`.
QueryExecutor openQuestDatabaseConnection() {
  if (kIsWeb) {
    return driftDatabase(name: 'queststore');
  }
  return LazyDatabase(() async {
    final file = await resolveQuestDatabaseFile();
    return NativeDatabase.createInBackground(file!);
  });
}
