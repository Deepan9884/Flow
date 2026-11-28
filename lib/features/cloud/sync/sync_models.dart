import 'dart:convert';
import '../../../core/db/fast_hash.dart';

/// One locally stored record in its portable (device independent) form.
class SyncItem {
  /// JSON as produced by the model. Media fields (see [SyncKind.mediaFields])
  /// still hold local file paths here; the engine converts them.
  final Map<String, dynamic> json;

  /// When the record last changed, if the model tracks it (e.g. `updatedAt`).
  /// Null means "unknown": the engine uses the time it noticed the change.
  final int? changedAtMs;

  const SyncItem(this.json, {this.changedAtMs});
}

/// Adapter between the sync engine and one kind of local data.
abstract class SyncKind {
  String get name;

  /// JSON keys that hold local file paths (wallpapers, sounds, avatars).
  List<String> get mediaFields => const [];

  /// Everything stored locally, keyed by the record's stable string id.
  Future<Map<String, SyncItem>> readLocal();

  /// Creates or replaces a record. [json] is portable. For every media field
  /// the key is present (value = local path, or null when cleared remotely)
  /// when the remote state is known, and ABSENT when the file could not be
  /// downloaded yet. In that case keep whatever the device already has.
  Future<void> applyRemote(String id, Map<String, dynamic> json);

  Future<void> deleteLocal(String id);

  /// Called once after a batch changed this kind so providers can reload.
  Future<void> onChanged();
}

/// A row of the remote `records` table.
class RemoteRecord {
  final String kind;
  final String id;

  /// Envelope `{ "v": <entity json>, "t": <changedAt ms> }`; null if [deleted].
  final Map<String, dynamic>? data;
  final bool deleted;

  /// Server assigned timestamp (ISO 8601). Null for records not yet pushed.
  final String? updatedAt;

  const RemoteRecord({
    required this.kind,
    required this.id,
    this.data,
    this.deleted = false,
    this.updatedAt,
  });

  int get serverMs => updatedAt == null ? 0 : (DateTime.tryParse(updatedAt!)?.millisecondsSinceEpoch ?? 0);

  /// Change time of the content, falling back to the server time for deletions.
  int get changedAtMs => deleted ? serverMs : ((data?['t'] as num?)?.toInt() ?? serverMs);
}

abstract class RemoteStore {
  /// Signed-in user id, or null when signed out.
  String? get userId;

  /// Records with `updated_at >= since` (all when null), oldest first.
  Future<List<RemoteRecord>> pull({String? since, int limit = 500});

  /// Inserts or replaces records (upsert on user/kind/id).
  Future<void> upsert(List<RemoteRecord> records);
}

/// Uploads/downloads the files referenced by media fields.
abstract class MediaStore {
  /// Stable, content based reference for a local file, or null if the file is
  /// missing or too large. Must be cheap to call repeatedly.
  Future<String?> refFor(String localPath);

  /// Makes sure the file behind [ref] exists remotely. Returns false on failure.
  Future<bool> ensureUploaded(String ref);

  /// Local path for [ref], downloading it if needed. Null on failure.
  Future<String?> localPathFor(String ref);
}

class NoMedia implements MediaStore {
  const NoMedia();
  @override
  Future<String?> refFor(String localPath) async => null;
  @override
  Future<bool> ensureUploaded(String ref) async => false;
  @override
  Future<String?> localPathFor(String ref) async => null;
}

// ---------------------------------------------------------------------------
// Canonical JSON + hashing
// ---------------------------------------------------------------------------

final RegExp _naiveIso = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?$');

/// Normalises JSON so the same data always serialises identically:
/// - map keys sorted (Postgres `jsonb` reorders keys),
/// - integral doubles become ints (`1.0` vs `1`),
/// - date-times without a zone (local time) become UTC, so two devices in
///   different time zones agree on the instant.
dynamic normalizeJson(dynamic v) {
  if (v is Map) {
    final keys = v.keys.map((k) => k.toString()).toList()..sort();
    return {for (final k in keys) k: normalizeJson(v[k])};
  }
  if (v is List) return v.map(normalizeJson).toList();
  if (v is double && v.isFinite && v == v.truncateToDouble()) return v.toInt();
  if (v is String && _naiveIso.hasMatch(v)) {
    final d = DateTime.tryParse(v);
    if (d != null) return d.toUtc().toIso8601String();
  }
  return v;
}

int hashJson(Map<String, dynamic> normalized) => fastHash(jsonEncode(normalized));

/// Round-trips through JSON so nested model objects (which generated
/// `toJson` leaves as objects) become plain maps and lists.
Map<String, dynamic> plainJson(Map<String, dynamic> m) =>
    jsonDecode(jsonEncode(m)) as Map<String, dynamic>;
