import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// What we knew about a record the last time it was in sync with the cloud.
class EntryState {
  final int hash;
  final int changedAt;

  /// Media fields whose file could not be downloaded yet: field -> remote ref.
  /// While set, the engine reports the remote ref as if the file were present,
  /// so a missing local copy is never pushed back as "the user removed it".
  final Map<String, String> pending;

  const EntryState(this.hash, this.changedAt, {this.pending = const {}});

  Map<String, dynamic> toJson() => {'h': hash, 't': changedAt, if (pending.isNotEmpty) 'p': pending};
  factory EntryState.fromJson(Map<String, dynamic> j) => EntryState(
        (j['h'] as num).toInt(),
        (j['t'] as num).toInt(),
        pending: (j['p'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())) ?? const {},
      );
}

/// Sidecar bookkeeping for sync. Lives next to the app data and is keyed by
/// user id, so signing in as someone else starts from a clean slate.
class SyncState {
  String? userId;

  /// `updated_at` of the newest remote record we have processed.
  String? cursor;

  /// `"kind|id"` -> last synced hash / change time.
  final Map<String, EntryState> entries = {};

  SyncState({this.userId, this.cursor});

  static String key(String kind, String id) => '$kind|$id';

  Iterable<String> idsOf(String kind) sync* {
    final prefix = '$kind|';
    for (final k in entries.keys) {
      if (k.startsWith(prefix)) yield k.substring(prefix.length);
    }
  }

  void reset(String? newUserId) {
    userId = newUserId;
    cursor = null;
    entries.clear();
  }

  Map<String, dynamic> toJson() => {
        'v': 1,
        'userId': userId,
        'cursor': cursor,
        'entries': {for (final e in entries.entries) e.key: e.value.toJson()},
      };

  factory SyncState.fromJson(Map<String, dynamic> j) {
    final s = SyncState(userId: j['userId'] as String?, cursor: j['cursor'] as String?);
    final raw = j['entries'];
    if (raw is Map) {
      raw.forEach((k, v) {
        try {
          s.entries[k as String] = EntryState.fromJson((v as Map).cast<String, dynamic>());
        } catch (_) {}
      });
    }
    return s;
  }
}

abstract class SyncStateStore {
  Future<SyncState> load();
  Future<void> save(SyncState state);
}

class FileSyncStateStore implements SyncStateStore {
  static const _fileName = 'flow_sync_state.json';

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  @override
  Future<SyncState> load() async {
    try {
      final f = await _file();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        if (j is Map<String, dynamic>) return SyncState.fromJson(j);
      }
    } catch (e) {
      debugPrint('Flow sync state load failed (starting clean): $e');
    }
    return SyncState();
  }

  @override
  Future<void> save(SyncState state) async {
    try {
      final f = await _file();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(state.toJson()), flush: true);
      await tmp.rename(f.path);
    } catch (e) {
      debugPrint('Flow sync state save failed: $e');
    }
  }
}

class MemorySyncStateStore implements SyncStateStore {
  SyncState? _saved;
  @override
  Future<SyncState> load() async =>
      _saved == null ? SyncState() : SyncState.fromJson(jsonDecode(jsonEncode(_saved!.toJson())) as Map<String, dynamic>);
  @override
  Future<void> save(SyncState state) async => _saved = state;
}
