import 'dart:convert';
import '../features/categories/models/category.dart';
import '../features/projects/models/focus_session.dart';
import '../features/projects/models/project.dart';
import '../features/tasks/models/completion_event.dart';
import '../features/tasks/models/task.dart';

/// Everything a backup file carries. Commits are intentionally excluded:
/// they are re-fetched from GitHub on the next sync.
class BackupData {
  final int version;
  final List<Task> tasks;
  final List<Category> categories;
  final List<Project> projects;
  final List<CompletionEvent> completions;
  final List<FocusSession> sessions;

  const BackupData({
    this.version = BackupCodec.version,
    this.tasks = const [],
    this.categories = const [],
    this.projects = const [],
    this.completions = const [],
    this.sessions = const [],
  });
}

class BackupCodec {
  static const int version = 2;

  static Map<String, dynamic> encode(BackupData d, DateTime now) => {
        'app': 'flow_todo',
        'version': version,
        'exportedAt': now.toIso8601String(),
        'tasks': d.tasks.map((e) => e.toJson()).toList(),
        'categories': d.categories.map((e) => e.toJson()).toList(),
        'projects': d.projects.map((e) => e.toJson()).toList(),
        'completions': d.completions.map((e) => e.toJson()).toList(),
        'sessions': d.sessions.map((e) => e.toJson()).toList(),
      };

  static String encodeString(BackupData d, DateTime now) =>
      jsonEncode(encode(d, now));

  /// Parses v1 or v2 files. Malformed individual entries are skipped; a file
  /// that is not a Flow backup throws [FormatException].
  static BackupData decode(String raw) {
    final dynamic decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> || decoded['app'] != 'flow_todo') {
      throw const FormatException('Not a Flow backup file');
    }
    final dynamic tasks = decoded['tasks'];
    final dynamic cats = decoded['categories'];
    if (tasks is! List || cats is! List) {
      throw const FormatException('Backup is missing tasks/categories');
    }
    return BackupData(
      version: (decoded['version'] as num?)?.toInt() ?? 1,
      tasks: _parse(tasks, Task.fromJson),
      categories: _parse(cats, Category.fromJson),
      projects: _parse(decoded['projects'], Project.fromJson),
      completions: _parse(decoded['completions'], CompletionEvent.fromJson),
      sessions: _parse(decoded['sessions'], FocusSession.fromJson),
    );
  }

  static List<T> _parse<T>(dynamic list, T Function(Map<String, dynamic>) f) {
    if (list is! List) return const [];
    final out = <T>[];
    for (final item in list) {
      if (item is! Map<String, dynamic>) continue;
      try {
        out.add(f(item));
      } catch (_) {
        // Skip malformed entries; keep the rest.
      }
    }
    return out;
  }

  /// Whether [incoming] should overwrite a local row last changed at [local].
  /// A missing local row is always taken; otherwise the newer one wins.
  static bool incomingWins(DateTime? local, DateTime incoming) =>
      local == null || incoming.isAfter(local);
}
