import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:isar/isar.dart';
import 'package:uuid/uuid.dart';
import '../../../core/db/app_database.dart';
import '../models/focus_session.dart';

/// The running focus session (endedAt == null), or null. Stored in Isar so it
/// survives closing the sheet or killing the app.
final activeFocusProvider = StateNotifierProvider<ActiveFocusNotifier, FocusSession?>((ref) {
  return ActiveFocusNotifier(ref);
});

/// All finished sessions, newest first. Re-reads when the active one changes.
final focusSessionsProvider = FutureProvider<List<FocusSession>>((ref) async {
  ref.watch(activeFocusProvider);
  final db = AppDatabase.instanceOrNull;
  if (db == null) return const [];
  final all = await db.focusSessions.where().sortByStartedAtDesc().findAll();
  return all.where((s) => s.endedAt != null).toList();
});

class ActiveFocusNotifier extends StateNotifier<FocusSession?> {
  ActiveFocusNotifier(this._ref) : super(null) {
    _restore();
  }

  final Ref _ref;
  Isar? get _db => AppDatabase.instanceOrNull;

  Future<void> _restore() async {
    try {
      final db = _db;
      if (db == null) return;
      final open = await db.focusSessions.filter().endedAtIsNull().sortByStartedAtDesc().findAll();
      if (open.isEmpty) return;
      // Keep the newest as the running one; close any stragglers.
      state = open.first;
      if (open.length > 1) {
        await db.writeTxn(() async {
          for (final s in open.skip(1)) {
            await db.focusSessions.put(_finish(s, s.startedAt));
          }
        });
      }
    } catch (e) {
      debugPrint('ActiveFocusNotifier restore failed: $e');
    }
  }

  static FocusSession _finish(FocusSession s, DateTime end, {String? note}) => s.copyWith(
        endedAt: end,
        durationSeconds: end.difference(s.startedAt).inSeconds.clamp(0, 24 * 3600),
        note: note ?? s.note,
      );

  /// Starts a session (finishing any running one first).
  Future<void> start({String? projectId, String? taskId, int? plannedSeconds}) async {
    if (state != null) await stop();
    final s = FocusSession(
      uuid: const Uuid().v4(),
      projectId: projectId,
      taskId: taskId,
      startedAt: DateTime.now(),
      plannedSeconds: plannedSeconds,
    );
    state = s;
    final db = _db;
    if (db != null) await db.writeTxn(() async => db.focusSessions.put(s));
  }

  /// Ends the running session. Sessions under 10 seconds are discarded.
  Future<void> stop({String? note}) async {
    final s = state;
    if (s == null) return;
    state = null;
    final done = _finish(s, DateTime.now(), note: note);
    final db = _db;
    if (db == null) return;
    await db.writeTxn(() async {
      if ((done.durationSeconds ?? 0) < 10) {
        await db.focusSessions.delete(done.isarId);
      } else {
        await db.focusSessions.put(done);
      }
    });
    _ref.invalidate(focusSessionsProvider);
  }
}
