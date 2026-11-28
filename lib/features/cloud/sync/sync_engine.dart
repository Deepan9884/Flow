import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'sync_models.dart';
import 'sync_state.dart';

enum SyncPhase { idle, syncing, offline, error, signedOut, attention }

class SyncStatus {
  final SyncPhase phase;
  final DateTime? lastSync;
  final String? message;

  /// Set when [phase] is [SyncPhase.attention]: number of local deletions
  /// the engine refused to push without confirmation.
  final int? blockedDeletions;

  const SyncStatus(this.phase, {this.lastSync, this.message, this.blockedDeletions});
}

class _Local {
  final Map<String, dynamic> portable;
  final int hash;
  final int? changedAtMs;
  const _Local(this.portable, this.hash, this.changedAtMs);
}

class _MassDelete implements Exception {
  final int count;
  _MassDelete(this.count);
}

/// Offline-first, diff-based two-way sync.
///
/// Nothing in the app has to tell the engine what changed. It remembers a
/// hash of every record as of the last sync ([SyncState]) and compares:
/// - hash differs            -> edited locally, push it
/// - id known but now gone   -> deleted locally, push a tombstone
/// - remote row newer        -> apply it locally
/// Conflicts resolve last-write-wins by change time.
class SyncEngine {
  SyncEngine({
    required this.remote,
    required List<SyncKind> kinds,
    required this.stateStore,
    this.media = const NoMedia(),
    DateTime Function()? now,
    Future<bool> Function()? localReady,
    this.pageSize = 500,
    this.pushBatchSize = 200,
  })  : kinds = {for (final k in kinds) k.name: k},
        _now = now ?? DateTime.now,
        _localReady = localReady ?? (() async => true);

  final RemoteStore remote;
  final Map<String, SyncKind> kinds;
  final SyncStateStore stateStore;
  final MediaStore media;
  final int pageSize;
  final int pushBatchSize;
  final DateTime Function() _now;
  final Future<bool> Function() _localReady;

  final ValueNotifier<SyncStatus> status = ValueNotifier(const SyncStatus(SyncPhase.idle));

  bool _running = false;
  bool _again = false;
  bool _allowMassDelete = false;

  bool get isRunning => _running;

  /// Runs a full pull + push. Calls made while a cycle is running are folded
  /// into one extra cycle afterwards.
  Future<void> sync() async {
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      do {
        _again = false;
        await _cycle();
      } while (_again);
    } finally {
      _running = false;
    }
  }

  /// User chose "push anyway" after the mass-delete guard paused sync.
  Future<void> confirmMassDelete() {
    _allowMassDelete = true;
    return sync();
  }

  /// User chose "restore from cloud": forget what we think was deleted and
  /// re-download everything that is still in the cloud.
  Future<void> restoreMissingFromCloud() async {
    final state = await stateStore.load();
    for (final kind in kinds.values) {
      final local = await kind.readLocal();
      for (final id in state.idsOf(kind.name).toList()) {
        if (!local.containsKey(id)) state.entries.remove(SyncState.key(kind.name, id));
      }
    }
    state.cursor = null;
    await stateStore.save(state);
    await sync();
  }

  Future<void> _cycle() async {
    final uid = remote.userId;
    if (uid == null) {
      _set(SyncPhase.signedOut);
      return;
    }
    if (!await _localReady()) {
      // If the local database failed to open, an empty snapshot would look
      // like "everything was deleted". Never sync in that state.
      _set(SyncPhase.error, message: 'Local storage is unavailable, sync paused.');
      return;
    }

    _set(SyncPhase.syncing);
    final state = await stateStore.load();
    if (state.userId != uid) state.reset(uid);
    final changed = <String>{};
    try {
      await _pull(state, changed);
      await _push(state);
      status.value = SyncStatus(SyncPhase.idle, lastSync: _now());
    } on _MassDelete catch (e) {
      status.value = SyncStatus(
        SyncPhase.attention,
        lastSync: status.value.lastSync,
        blockedDeletions: e.count,
        message: '${e.count} items are missing on this device. Sync is paused so nothing is deleted by mistake.',
      );
    } catch (e, st) {
      debugPrint('Flow sync failed: $e\n$st');
      if (_isOffline(e)) {
        _set(SyncPhase.offline, message: 'No connection. Changes will sync when you are back online.');
      } else {
        _set(SyncPhase.error, message: _friendly(e));
      }
    } finally {
      await stateStore.save(state);
      for (final name in changed) {
        try {
          await kinds[name]?.onChanged();
        } catch (e) {
          debugPrint('Flow sync onChanged($name) failed: $e');
        }
      }
    }
  }

  void _set(SyncPhase phase, {String? message}) {
    status.value = SyncStatus(phase, lastSync: status.value.lastSync, message: message);
  }

  // ---------------------------------------------------------------------------
  // Local snapshots
  // ---------------------------------------------------------------------------

  Future<Map<String, _Local>> _snapshot(SyncKind kind, SyncState state) async {
    final raw = await kind.readLocal();
    final out = <String, _Local>{};
    for (final e in raw.entries) {
      final portable = await _toPortable(kind, e.value.json);
      // A file that failed to download keeps its remote reference, so a
      // missing local copy is never mistaken for "the user removed it".
      final pending = state.entries[SyncState.key(kind.name, e.key)]?.pending ?? const {};
      for (final p in pending.entries) {
        portable.putIfAbsent('${p.key}Ref', () => p.value);
      }
      out[e.key] = _Local(portable, hashJson(portable), e.value.changedAtMs);
    }
    return out;
  }

  Future<Map<String, dynamic>> _toPortable(SyncKind kind, Map<String, dynamic> json) async {
    final m = Map<String, dynamic>.from(normalizeJson(json) as Map);
    for (final f in kind.mediaFields) {
      final path = m.remove(f);
      if (path is String && path.isNotEmpty) {
        final ref = await media.refFor(path);
        if (ref != null) m['${f}Ref'] = ref;
      }
    }
    return m;
  }

  // ---------------------------------------------------------------------------
  // Pull
  // ---------------------------------------------------------------------------

  Future<void> _pull(SyncState state, Set<String> changed) async {
    final snaps = <String, Map<String, _Local>>{};
    final applied = <String, Set<String>>{};

    // Records whose files could not be downloaded last time are retried by
    // re-reading everything; identical records are skipped cheaply.
    final retryAll = state.entries.values.any((e) => e.pending.isNotEmpty);
    String? since = retryAll ? null : state.cursor;

    while (true) {
      final page = await remote.pull(since: since, limit: pageSize);
      if (page.isEmpty) break;
      for (final r in page) {
        await _applyRecord(r, state, snaps, changed, applied);
      }
      final last = page.last.updatedAt;
      final progressed = last != null && last != since;
      if (last != null) {
        since = last;
        if (state.cursor == null || last.compareTo(state.cursor!) > 0) state.cursor = last;
      }
      if (page.length < pageSize || !progressed) break;
    }

    // Re-read what we wrote, so stored hashes reflect local normalisation
    // (not whatever shape the server returned).
    for (final entry in applied.entries) {
      final kind = kinds[entry.key]!;
      final fresh = await _snapshot(kind, state);
      for (final id in entry.value) {
        final key = SyncState.key(entry.key, id);
        final old = state.entries[key];
        final l = fresh[id];
        if (old != null && l != null) {
          state.entries[key] = EntryState(l.hash, old.changedAt, pending: old.pending);
        }
      }
    }
  }

  Future<void> _applyRecord(
    RemoteRecord r,
    SyncState state,
    Map<String, Map<String, _Local>> snaps,
    Set<String> changed,
    Map<String, Set<String>> applied,
  ) async {
    final kind = kinds[r.kind];
    if (kind == null) return; // written by a newer app version; ignore
    final key = SyncState.key(r.kind, r.id);
    final s = state.entries[key];
    final snap = snaps[r.kind] ??= await _snapshot(kind, state);
    final l = snap[r.id];
    final remoteT = r.changedAtMs;

    if (r.deleted) {
      if (l == null) {
        state.entries.remove(key);
        return;
      }
      final dirty = s == null || l.hash != s.hash;
      final localT = l.changedAtMs ?? s?.changedAt ?? 0;
      if (dirty && localT > remoteT) return; // edited after the delete: keep it, it gets re-uploaded
      await kind.deleteLocal(r.id);
      snap.remove(r.id);
      state.entries.remove(key);
      changed.add(r.kind);
      return;
    }

    final v = r.data?['v'];
    if (v is! Map) return;
    final remotePortable = Map<String, dynamic>.from(normalizeJson(v) as Map);
    final remoteHash = hashJson(remotePortable);
    final hasPending = s?.pending.isNotEmpty ?? false;

    bool apply;
    if (l == null) {
      if (s != null && remoteT <= s.changedAt) {
        apply = false; // we deleted it and have not pushed the tombstone yet
      } else {
        apply = true;
      }
    } else if (remoteHash == l.hash && !hasPending) {
      state.entries[key] = EntryState(l.hash, remoteT);
      apply = false;
    } else {
      final dirty = s == null || l.hash != s.hash;
      if (hasPending && !dirty) {
        apply = true; // retry the file download
      } else if (!dirty) {
        apply = true; // plain remote update
      } else {
        final localT = l.changedAtMs ?? s?.changedAt ?? 0;
        apply = remoteT > localT; // true conflict: last write wins
      }
    }
    if (!apply) return;

    final json = Map<String, dynamic>.from(remotePortable);
    final pending = <String, String>{};
    for (final f in kind.mediaFields) {
      final ref = json.remove('${f}Ref');
      if (ref is String && ref.isNotEmpty) {
        final path = await media.localPathFor(ref);
        if (path != null) {
          json[f] = path;
        } else {
          pending[f] = ref; // key stays absent: adapter keeps the existing file
        }
      } else {
        json[f] = null; // cleared on the other device
      }
    }
    // A retry whose file still cannot be downloaded changes nothing: do not
    // rewrite identical data (that would reload the UI on every sync).
    if (l != null && hasPending && remoteHash == l.hash && mapEquals(pending, s?.pending)) return;

    await kind.applyRemote(r.id, json);
    state.entries[key] = EntryState(remoteHash, remoteT, pending: pending);
    snap[r.id] = _Local(remotePortable, remoteHash, remoteT);
    changed.add(r.kind);
    (applied[r.kind] ??= <String>{}).add(r.id);
  }

  // ---------------------------------------------------------------------------
  // Push
  // ---------------------------------------------------------------------------

  Future<void> _push(SyncState state) async {
    final upserts = <RemoteRecord>[];
    final pendingEntries = <String, EntryState>{};
    final deletions = <String>[]; // "kind|id"
    final nowMs = _now().millisecondsSinceEpoch;

    for (final kind in kinds.values) {
      final snap = await _snapshot(kind, state);
      for (final e in snap.entries) {
        final key = SyncState.key(kind.name, e.key);
        final s = state.entries[key];
        if (s != null && s.hash == e.value.hash) continue;

        // Files must be in the cloud before the record that points at them.
        var filesOk = true;
        for (final f in kind.mediaFields) {
          final ref = e.value.portable['${f}Ref'];
          if (ref is String && !await media.ensureUploaded(ref)) filesOk = false;
        }
        if (!filesOk) continue; // stays dirty; retried next cycle

        final t = e.value.changedAtMs ?? nowMs;
        upserts.add(RemoteRecord(kind: kind.name, id: e.key, data: {'v': e.value.portable, 't': t}));
        // Keep the "file still to download" marker so it is retried later.
        pendingEntries[key] = EntryState(e.value.hash, t, pending: s?.pending ?? const {});
      }
      for (final id in state.idsOf(kind.name)) {
        if (!snap.containsKey(id)) deletions.add(SyncState.key(kind.name, id));
      }
    }

    final known = state.entries.length;
    if (!_allowMassDelete && deletions.length > _max(20, known ~/ 2)) {
      throw _MassDelete(deletions.length);
    }

    for (var i = 0; i < upserts.length; i += pushBatchSize) {
      final batch = upserts.sublist(i, _min(i + pushBatchSize, upserts.length));
      await remote.upsert(batch);
      for (final r in batch) {
        final key = SyncState.key(r.kind, r.id);
        state.entries[key] = pendingEntries[key]!;
      }
    }

    for (var i = 0; i < deletions.length; i += pushBatchSize) {
      final batch = deletions.sublist(i, _min(i + pushBatchSize, deletions.length));
      await remote.upsert([
        for (final key in batch)
          RemoteRecord(
            kind: key.substring(0, key.indexOf('|')),
            id: key.substring(key.indexOf('|') + 1),
            deleted: true,
          ),
      ]);
      for (final key in batch) {
        state.entries.remove(key);
      }
    }
    _allowMassDelete = false;
  }

  static int _max(int a, int b) => a > b ? a : b;
  static int _min(int a, int b) => a < b ? a : b;

  // ---------------------------------------------------------------------------
  // Errors
  // ---------------------------------------------------------------------------

  static bool _isOffline(Object e) {
    if (e is SocketException || e is TimeoutException) return true;
    final s = e.toString();
    return s.contains('SocketException') ||
        s.contains('Failed host lookup') ||
        s.contains('ClientException') ||
        s.contains('Connection closed') ||
        s.contains('Network is unreachable');
  }

  static String _friendly(Object e) {
    final s = e.toString();
    if (s.contains('JWT') || s.contains('401') || s.contains('403')) {
      return 'Your session expired. Please sign in again.';
    }
    if (s.contains('relation') && s.contains('does not exist')) {
      return 'The cloud tables are missing. Run supabase/schema.sql in your Supabase project.';
    }
    return 'Sync problem: $s';
  }
}
