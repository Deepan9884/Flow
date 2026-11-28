import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:isar/isar.dart';
import '../../../../core/db/app_database.dart';
import '../../../../core/db/fast_hash.dart';
import '../../../../core/theme/theme_config.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../services/notification_service.dart';
import '../../../analytics/analytics_providers.dart';
import '../../../categories/models/category.dart';
import '../../../categories/providers/category_provider.dart';
import '../../../projects/models/commit_event.dart';
import '../../../projects/models/focus_session.dart';
import '../../../projects/models/project.dart';
import '../../../projects/providers/focus_provider.dart';
import '../../../projects/providers/project_provider.dart';
import '../../../tasks/models/completion_event.dart';
import '../../../tasks/models/task.dart';
import '../../../tasks/providers/task_provider.dart';
import '../sync_models.dart';

Isar? get _db => AppDatabase.instanceOrNull;

// ---------------------------------------------------------------------------
// Tasks
// ---------------------------------------------------------------------------

class TaskKind implements SyncKind {
  TaskKind(this.ref);
  final Ref ref;

  @override
  String get name => 'task';

  /// Both are paths on this device; the engine swaps them for cloud references.
  @override
  List<String> get mediaFields => const ['wallpaperPath', 'soundPath'];

  @override
  Future<Map<String, SyncItem>> readLocal() async {
    final db = _db;
    if (db == null) return {};
    final tasks = await db.tasks.where().findAll();
    return {
      for (final t in tasks)
        t.uuid: SyncItem(
          plainJson(t.toJson())..remove('customFields'), // never persisted locally
          changedAtMs: t.updatedAt.millisecondsSinceEpoch,
        ),
    };
  }

  @override
  Future<void> applyRemote(String id, Map<String, dynamic> json) async {
    final db = _db;
    if (db == null) return;
    final existing = await db.tasks.get(id.hashCode);
    final merged = Map<String, dynamic>.from(json);
    for (final f in mediaFields) {
      if (!json.containsKey(f)) merged[f] = existing == null ? null : (f == 'wallpaperPath' ? existing.wallpaperPath : existing.soundPath);
    }
    final task = Task.fromJson(merged);
    await db.writeTxn(() => db.tasks.put(task));
  }

  @override
  Future<void> deleteLocal(String id) async {
    final db = _db;
    if (db == null) return;
    await db.writeTxn(() => db.tasks.delete(id.hashCode));
    await NotificationService.cancelTaskReminder(id);
  }

  @override
  Future<void> onChanged() async {
    // Reloading also reschedules reminders for every future task.
    await ref.read(taskListProvider.notifier).reloadTasks();
    ref.invalidate(completionLogProvider);
  }
}

// ---------------------------------------------------------------------------
// Categories
// ---------------------------------------------------------------------------

class CategoryKind implements SyncKind {
  CategoryKind(this.ref);
  final Ref ref;

  @override
  String get name => 'category';
  @override
  List<String> get mediaFields => const [];

  @override
  Future<Map<String, SyncItem>> readLocal() async {
    final db = _db;
    if (db == null) return {};
    final all = await db.categorys.where().findAll();
    return {for (final c in all) c.uuid: SyncItem(plainJson(c.toJson()))};
  }

  @override
  Future<void> applyRemote(String id, Map<String, dynamic> json) async {
    final db = _db;
    if (db == null) return;
    final c = Category.fromJson(json);
    await db.writeTxn(() => db.categorys.put(c));
  }

  @override
  Future<void> deleteLocal(String id) async {
    final db = _db;
    if (db == null) return;
    await db.writeTxn(() => db.categorys.delete(id.hashCode));
  }

  @override
  Future<void> onChanged() => ref.read(categoryListProvider.notifier).reload();
}

// ---------------------------------------------------------------------------
// Projects (GitHub commits are re-fetched, not synced)
// ---------------------------------------------------------------------------

class ProjectKind implements SyncKind {
  ProjectKind(this.ref);
  final Ref ref;

  @override
  String get name => 'project';
  @override
  List<String> get mediaFields => const [];

  @override
  Future<Map<String, SyncItem>> readLocal() async {
    final db = _db;
    if (db == null) return {};
    final all = await db.projects.where().findAll();
    return {
      for (final p in all)
        p.uuid: SyncItem(
          // "last seen" drives a per-device "new commits" badge.
          plainJson(p.toJson())..remove('lastSeenAt'),
          changedAtMs: p.updatedAt.millisecondsSinceEpoch,
        ),
    };
  }

  @override
  Future<void> applyRemote(String id, Map<String, dynamic> json) async {
    final db = _db;
    if (db == null) return;
    final existing = await db.projects.get(fastHash(id));
    final project = Project.fromJson(json).copyWith(lastSeenAt: existing?.lastSeenAt);
    await db.writeTxn(() => db.projects.put(project));
  }

  @override
  Future<void> deleteLocal(String id) async {
    final db = _db;
    if (db == null) return;
    await db.writeTxn(() async {
      await db.projects.delete(fastHash(id));
      await db.commitEvents.filter().projectIdEqualTo(id).deleteAll();
    });
  }

  @override
  Future<void> onChanged() async {
    await ref.read(projectListProvider.notifier).load();
    await ref.read(commitLogProvider.notifier).load();
  }
}

// ---------------------------------------------------------------------------
// Focus sessions (only finished ones: a running timer belongs to one device)
// ---------------------------------------------------------------------------

class FocusSessionKind implements SyncKind {
  FocusSessionKind(this.ref);
  final Ref ref;

  @override
  String get name => 'focus_session';
  @override
  List<String> get mediaFields => const [];

  @override
  Future<Map<String, SyncItem>> readLocal() async {
    final db = _db;
    if (db == null) return {};
    final all = await db.focusSessions.where().findAll();
    return {
      for (final s in all.where((s) => s.endedAt != null)) s.uuid: SyncItem(plainJson(s.toJson())),
    };
  }

  @override
  Future<void> applyRemote(String id, Map<String, dynamic> json) async {
    final db = _db;
    if (db == null) return;
    final s = FocusSession.fromJson(json);
    await db.writeTxn(() => db.focusSessions.put(s));
  }

  @override
  Future<void> deleteLocal(String id) async {
    final db = _db;
    if (db == null) return;
    await db.writeTxn(() => db.focusSessions.delete(fastHash(id)));
  }

  @override
  Future<void> onChanged() async => ref.invalidate(focusSessionsProvider);
}

// ---------------------------------------------------------------------------
// Completion history (analytics)
// ---------------------------------------------------------------------------

class CompletionKind implements SyncKind {
  CompletionKind(this.ref);
  final Ref ref;

  @override
  String get name => 'completion';
  @override
  List<String> get mediaFields => const [];

  @override
  Future<Map<String, SyncItem>> readLocal() async {
    final db = _db;
    if (db == null) return {};
    final all = await db.completionEvents.where().findAll();
    return {for (final e in all) e.uuid: SyncItem(plainJson(e.toJson()))};
  }

  @override
  Future<void> applyRemote(String id, Map<String, dynamic> json) async {
    final db = _db;
    if (db == null) return;
    final e = CompletionEvent.fromJson(json);
    await db.writeTxn(() => db.completionEvents.put(e));
  }

  @override
  Future<void> deleteLocal(String id) async {
    final db = _db;
    if (db == null) return;
    await db.writeTxn(() => db.completionEvents.delete(fastHash(id)));
  }

  @override
  Future<void> onChanged() async => ref.invalidate(completionLogProvider);
}

// ---------------------------------------------------------------------------
// Appearance (one record). Notification switches and alert sounds stay
// per-device, as does the light/dark choice when it follows the system.
// ---------------------------------------------------------------------------

class ThemeKind implements SyncKind {
  ThemeKind(this.ref);
  final Ref ref;

  static const id = 'main';

  @override
  String get name => 'theme';

  @override
  List<String> get mediaFields => const ['appWallpaperPath'];

  @override
  Future<Map<String, SyncItem>> readLocal() async {
    final db = _db;
    if (db == null) return {};
    final t = await db.themeConfigs.where().findFirst();
    if (t == null) return {};
    final json = plainJson(t.toJson())
      ..remove('uuid')
      ..remove('notificationsEnabled');
    if (t.followSystem) json['isDark'] = false; // derived from the OS on each device
    return {id: SyncItem(json)};
  }

  @override
  Future<void> applyRemote(String _, Map<String, dynamic> json) async {
    final db = _db;
    if (db == null) return;
    final existing = await db.themeConfigs.where().findFirst() ?? ThemeConfig.flowDefault;
    final remote = ThemeConfig.fromJson({...json, 'uuid': existing.uuid});
    final merged = remote.copyWith(
      notificationsEnabled: existing.notificationsEnabled,
      isDark: remote.followSystem ? existing.isDark : remote.isDark,
      appWallpaperPath: json.containsKey('appWallpaperPath') ? remote.appWallpaperPath : existing.appWallpaperPath,
    );
    await db.writeTxn(() => db.themeConfigs.put(merged));
  }

  @override
  Future<void> deleteLocal(String id) async {} // the theme row is never deleted

  @override
  Future<void> onChanged() => ref.read(themeProvider.notifier).reload();
}
