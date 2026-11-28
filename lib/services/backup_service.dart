import 'dart:io';
import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';
import '../core/db/app_database.dart';
import '../features/categories/models/category.dart';
import '../features/projects/models/focus_session.dart';
import '../features/projects/models/project.dart';
import '../features/tasks/models/completion_event.dart';
import '../features/tasks/models/task.dart';
import '../features/tasks/services/task_completion_writer.dart';
import 'backup_codec.dart';

/// Versioned JSON backup. Import is a *merge by uuid*: re-importing the same
/// file never duplicates anything, task/category links stay intact, and the
/// newer edit wins when both sides changed.
class BackupService {
  static const int backupVersion = BackupCodec.version;

  static Isar _db() {
    final isar = AppDatabase.instanceOrNull;
    if (isar == null) throw StateError('Database is not available.');
    return isar;
  }

  /// Backup file contents plus a suggested file name.
  static Future<({String fileName, String json})> buildBackup() async {
    final isar = _db();
    final now = DateTime.now();
    final data = BackupData(
      tasks: await isar.tasks.where().findAll(),
      categories: await isar.categorys.where().findAll(),
      projects: await isar.projects.where().findAll(),
      completions: await isar.completionEvents.where().findAll(),
      sessions: await isar.focusSessions.where().findAll(),
    );
    final stamp = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    return (
      fileName: 'flow_backup_$stamp.json',
      json: BackupCodec.encodeString(data, now),
    );
  }

  /// Writes a backup into the app documents directory (fallback location).
  static Future<String> exportToFile() async {
    final b = await buildBackup();
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/${b.fileName}');
    await file.writeAsString(b.json);
    return file.path;
  }

  static Future<BackupResult> importFromFile(String path) async =>
      importFromString(await File(path).readAsString());

  static Future<BackupResult> importFromString(String raw) async {
    final data = BackupCodec.decode(raw);
    final isar = _db();
    var tasks = 0, categories = 0, projects = 0;

    await isar.writeTxn(() async {
      for (final c in data.categories) {
        if (await isar.categorys.get(c.isarId) == null) {
          await isar.categorys.put(c);
          categories++;
        }
      }
      for (final p in data.projects) {
        final local = await isar.projects.get(p.isarId);
        if (BackupCodec.incomingWins(local?.updatedAt, p.updatedAt)) {
          await isar.projects.put(p);
          projects++;
        }
      }
      for (final t in data.tasks) {
        final local = await isar.tasks.get(t.isarId);
        if (BackupCodec.incomingWins(local?.updatedAt, t.updatedAt)) {
          await isar.tasks.put(t);
          tasks++;
        }
      }
      await isar.completionEvents.putAll(data.completions);
      await isar.focusSessions.putAll(data.sessions);
    });

    // Older (v1) backups have no completion history: derive it.
    await backfillCompletions(isar);
    return BackupResult(tasks: tasks, categories: categories, projects: projects);
  }
}

class BackupResult {
  final int tasks;
  final int categories;
  final int projects;

  const BackupResult({required this.tasks, required this.categories, this.projects = 0});
}
