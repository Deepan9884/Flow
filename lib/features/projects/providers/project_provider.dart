import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:isar/isar.dart';
import 'package:uuid/uuid.dart';
import '../../../core/db/app_database.dart';
import '../../profile/models/user_profile.dart';
import '../../profile/providers/user_profile_provider.dart';
import '../../tasks/models/task.dart';
import '../../tasks/providers/task_provider.dart';
import '../models/commit_event.dart';
import '../models/project.dart';
import '../services/github_service.dart';

/// Accent colour per language, used for new GitHub-backed projects.
int languageColor(String? language) {
  switch ((language ?? '').toLowerCase()) {
    case 'dart':
      return 0xFF0EA5E9;
    case 'javascript':
      return 0xFFF59E0B;
    case 'typescript':
      return 0xFF2563EB;
    case 'python':
      return 0xFF16A34A;
    case 'java':
    case 'kotlin':
      return 0xFFEF4444;
    case 'swift':
      return 0xFFF97316;
    case 'c++':
    case 'c':
    case 'c#':
      return 0xFF7C3AED;
    case 'html':
    case 'css':
      return 0xFFEC4899;
    default:
      return 0xFF64748B;
  }
}

final projectListProvider = StateNotifierProvider<ProjectNotifier, List<Project>>((ref) {
  return ProjectNotifier(ref);
});

final commitLogProvider = StateNotifierProvider<CommitLogNotifier, List<CommitEvent>>((ref) {
  return CommitLogNotifier();
});

final projectSyncProvider = StateNotifierProvider<ProjectSyncNotifier, ProjectSyncState>((ref) {
  return ProjectSyncNotifier(ref);
});

class ProjectNotifier extends StateNotifier<List<Project>> {
  ProjectNotifier(this._ref) : super(const []) {
    load();
  }

  final Ref _ref;
  Isar? get _db => AppDatabase.instanceOrNull;

  Future<void> load() async {
    try {
      final db = _db;
      if (db == null) return;
      final all = await db.projects.where().findAll();
      all.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      if (!listEquals(state, all)) state = all;
    } catch (e) {
      debugPrint('ProjectNotifier load failed: $e');
    }
  }

  Future<void> _put(Project p) async {
    final db = _db;
    if (db == null) {
      state = [p, ...state.where((x) => x.uuid != p.uuid)];
      return;
    }
    await db.writeTxn(() async => db.projects.put(p));
    await load();
  }

  Future<Project> create({
    required String name,
    String? description,
    int? colorValue,
    ProjectStatus status = ProjectStatus.active,
    DateTime? deadline,
    String? githubRepo,
  }) async {
    final now = DateTime.now();
    final p = Project(
      uuid: const Uuid().v4(),
      name: name.trim(),
      description: description,
      colorValue: colorValue ?? 0xFF0058BE,
      status: status,
      deadline: deadline,
      githubRepo: githubRepo,
      lastSeenAt: now,
      createdAt: now,
      updatedAt: now,
    );
    await _put(p);
    return p;
  }

  Future<void> update(Project p) => _put(p.copyWith(updatedAt: DateTime.now()));

  Future<void> setArchived(String uuid, bool archived) async {
    final p = state.where((x) => x.uuid == uuid).firstOrNull;
    if (p != null) await update(p.copyWith(archived: archived));
  }

  /// Marks every commit so far as seen (clears the "+N new" badge).
  Future<void> markSeen(String uuid) async {
    final p = state.where((x) => x.uuid == uuid).firstOrNull;
    if (p == null) return;
    await _put(p.copyWith(lastSeenAt: DateTime.now()));
  }

  /// Deletes a project, its commit history, and unlinks its tasks.
  Future<void> delete(String uuid) async {
    final db = _db;
    if (db == null) {
      state = state.where((x) => x.uuid != uuid).toList();
      return;
    }
    await db.writeTxn(() async {
      await db.projects.delete(Project(
        uuid: uuid,
        name: '',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ).isarId);
      await db.commitEvents.filter().projectIdEqualTo(uuid).deleteAll();
      final tasks = await db.tasks.filter().projectIdEqualTo(uuid).findAll();
      for (final t in tasks) {
        await db.tasks.put(t.copyWith(projectId: null));
      }
    });
    await load();
    await _ref.read(commitLogProvider.notifier).load();
    await _ref.read(taskListProvider.notifier).reloadTasks();
  }

  /// Creates projects for repos not yet known (archived ones are never
  /// resurrected) and refreshes metadata of existing ones. Returns how many
  /// projects were created.
  Future<int> importRepos(List<GitHubRepoItem> repos) async {
    final db = _db;
    if (db == null) return 0;
    final byRepo = {
      for (final p in state)
        if (p.githubRepo != null) p.githubRepo!.toLowerCase(): p,
    };
    final now = DateTime.now();
    var created = 0;
    final toLink = <Project>[];
    await db.writeTxn(() async {
      for (final r in repos) {
        if (r.fullName.isEmpty) continue;
        final existing = byRepo[r.fullName.toLowerCase()];
        if (existing != null) {
          await db.projects.put(existing.copyWith(
            description: existing.description ?? (r.description.isEmpty ? null : r.description),
            language: r.language,
            htmlUrl: r.htmlUrl,
            stars: r.starsCount,
            openIssues: r.openIssuesCount,
          ));
        } else {
          final p = Project(
            uuid: const Uuid().v4(),
            name: r.name,
            description: r.description.isEmpty ? null : r.description,
            colorValue: languageColor(r.language),
            githubRepo: r.fullName,
            language: r.language,
            htmlUrl: r.htmlUrl,
            stars: r.starsCount,
            openIssues: r.openIssuesCount,
            lastSeenAt: now,
            createdAt: now,
            updatedAt: now,
          );
          await db.projects.put(p);
          toLink.add(p);
          created++;
        }
      }
      // Strong-signal link: tasks titled "[repo] ..." belong to that project.
      for (final p in toLink) {
        final tasks = await db.tasks
            .filter()
            .projectIdIsNull()
            .and()
            .titleStartsWith('[${p.name}]', caseSensitive: false)
            .findAll();
        for (final t in tasks) {
          await db.tasks.put(t.copyWith(projectId: p.uuid));
        }
      }
    });
    await load();
    if (toLink.isNotEmpty) await _ref.read(taskListProvider.notifier).reloadTasks();
    return created;
  }
}

class CommitLogNotifier extends StateNotifier<List<CommitEvent>> {
  CommitLogNotifier() : super(const []) {
    load();
  }

  Future<void> load() async {
    try {
      final db = AppDatabase.instanceOrNull;
      if (db == null) return;
      final all = await db.commitEvents.where().sortByCommittedAtDesc().findAll();
      if (!listEquals(state, all)) state = all;
    } catch (e) {
      debugPrint('CommitLogNotifier load failed: $e');
    }
  }
}

class ProjectSyncState {
  final bool syncing;
  final String? error;
  final DateTime? lastRun;
  final int? rateRemaining;
  final int newCommits;
  const ProjectSyncState({
    this.syncing = false,
    this.error,
    this.lastRun,
    this.rateRemaining,
    this.newCommits = 0,
  });

  ProjectSyncState copyWith({
    bool? syncing,
    String? error,
    bool clearError = false,
    DateTime? lastRun,
    int? rateRemaining,
    int? newCommits,
  }) =>
      ProjectSyncState(
        syncing: syncing ?? this.syncing,
        error: clearError ? null : (error ?? this.error),
        lastRun: lastRun ?? this.lastRun,
        rateRemaining: rateRemaining ?? this.rateRemaining,
        newCommits: newCommits ?? this.newCommits,
      );
}

class ProjectSyncNotifier extends StateNotifier<ProjectSyncState> {
  ProjectSyncNotifier(this._ref) : super(const ProjectSyncState());

  final Ref _ref;
  static const _minGap = Duration(minutes: 5);

  /// Imports repos and pulls new commits. Throttled to once per 5 minutes
  /// unless [force]. Safe to call often (app open, resume, pull-to-refresh).
  Future<void> syncAll({bool force = false}) async {
    if (state.syncing) return;
    final last = state.lastRun;
    if (!force && last != null && DateTime.now().difference(last) < _minGap) return;

    final username = _ref.read(userProfileProvider).githubUsername.trim();
    if (username.isEmpty) {
      state = state.copyWith(error: 'Connect your GitHub username in Profile to track commits.');
      return;
    }
    final db = AppDatabase.instanceOrNull;
    if (db == null) return;

    state = state.copyWith(syncing: true, clearError: true);
    var added = 0;
    String? error;
    int? remaining;
    try {
      final reposRes = await GithubService.fetchRepos(username);
      remaining = reposRes.rateRemaining;
      final repoByName = <String, GitHubRepoItem>{};
      if (reposRes.ok) {
        for (final r in reposRes.data!) {
          repoByName[r.fullName.toLowerCase()] = r;
        }
        await _ref.read(projectListProvider.notifier).importRepos(reposRes.data!);
      } else {
        error = reposRes.error;
      }

      final projects = _ref.read(projectListProvider)
          .where((p) => !p.archived && p.githubRepo != null)
          .toList()
        ..sort((a, b) {
          // Never-synced first, then most recently updated repos.
          if ((a.lastSyncedAt == null) != (b.lastSyncedAt == null)) {
            return a.lastSyncedAt == null ? -1 : 1;
          }
          final ra = repoByName[a.githubRepo!.toLowerCase()]?.updatedAt ?? a.updatedAt;
          final rb = repoByName[b.githubRepo!.toLowerCase()]?.updatedAt ?? b.updatedAt;
          return rb.compareTo(ra);
        });

      for (final p in projects) {
        if (error != null && (remaining ?? 1) <= 0) break;
        final repo = repoByName[p.githubRepo!.toLowerCase()];
        // Skip repos untouched since the last successful sync.
        if (p.lastSyncedAt != null && repo != null && repo.updatedAt.isBefore(p.lastSyncedAt!)) {
          continue;
        }
        final since = p.lastSyncedAt?.subtract(const Duration(days: 1)) ??
            DateTime.now().subtract(const Duration(days: 365));
        final res = await GithubService.fetchCommits(
          projectId: p.uuid,
          fullName: p.githubRepo!,
          author: username,
          since: since,
        );
        remaining = res.rateRemaining ?? remaining;
        if (!res.ok) {
          error = res.error;
          if ((res.rateRemaining ?? 1) <= 0) break;
          continue;
        }
        final known = await db.commitEvents.filter().projectIdEqualTo(p.uuid).count();
        await db.writeTxn(() async {
          await db.commitEvents.putAll(res.data!);
          final latest = await db.projects.get(p.isarId);
          if (latest != null) {
            await db.projects.put(latest.copyWith(lastSyncedAt: DateTime.now()));
          }
        });
        final after = await db.commitEvents.filter().projectIdEqualTo(p.uuid).count();
        added += after - known;
      }

      await _ref.read(projectListProvider.notifier).load();
      await _ref.read(commitLogProvider.notifier).load();
    } catch (e) {
      error = 'Sync failed: $e';
    }
    state = state.copyWith(
      syncing: false,
      lastRun: DateTime.now(),
      rateRemaining: remaining,
      newCommits: added,
      error: error,
      clearError: error == null,
    );
  }
}

/// Number of commits on [project] that landed since it was last opened.
int unseenCommitCount(Project p, List<CommitEvent> commits) {
  final seen = p.lastSeenAt;
  if (seen == null) return 0;
  return commits.where((c) => c.projectId == p.uuid && c.committedAt.isAfter(seen)).length;
}

/// Local-day -> commit count for the given commits.
Map<DateTime, int> commitsByDay(Iterable<CommitEvent> commits) {
  final out = <DateTime, int>{};
  for (final c in commits) {
    final d = DateTime(c.committedAt.year, c.committedAt.month, c.committedAt.day);
    out[d] = (out[d] ?? 0) + 1;
  }
  return out;
}

/// Colour helper for status pills.
Color statusColor(ProjectStatus s) {
  switch (s) {
    case ProjectStatus.active:
      return const Color(0xFF16A34A);
    case ProjectStatus.planning:
      return const Color(0xFF3B82F6);
    case ProjectStatus.paused:
      return const Color(0xFFF59E0B);
    case ProjectStatus.done:
      return const Color(0xFF7C3AED);
  }
}
