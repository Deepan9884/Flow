import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sync_models.dart';

SupabaseClient get _client => Supabase.instance.client;

/// The `records` table (see supabase/schema.sql).
class SupabaseRemoteStore implements RemoteStore {
  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Future<List<RemoteRecord>> pull({String? since, int limit = 500}) async {
    var q = _client.from('records').select('kind,id,data,deleted,updated_at');
    if (since != null) q = q.gte('updated_at', since);
    final rows = await q.order('updated_at', ascending: true).limit(limit);
    return [
      for (final r in rows)
        RemoteRecord(
          kind: r['kind'] as String,
          id: r['id'] as String,
          data: (r['data'] as Map?)?.cast<String, dynamic>(),
          deleted: r['deleted'] as bool? ?? false,
          updatedAt: r['updated_at'] as String?,
        ),
    ];
  }

  @override
  Future<void> upsert(List<RemoteRecord> records) async {
    final uid = userId;
    if (uid == null) throw StateError('Not signed in');
    if (records.isEmpty) return;
    await _client.from('records').upsert(
      [
        for (final r in records)
          {
            'user_id': uid,
            'kind': r.kind,
            'id': r.id,
            'data': r.deleted ? null : r.data,
            'deleted': r.deleted,
          },
      ],
      onConflict: 'user_id,kind,id',
    );
  }
}

/// Images and sounds in the private `media` storage bucket.
///
/// Files are content addressed: the reference is `<hash>-<name>`, stored in the
/// bucket as `<userId>/<reference>`. The same file is therefore uploaded once,
/// no matter how many tasks use it.
class SupabaseMediaStore implements MediaStore {
  static const _bucket = 'media';
  static const maxBytes = 20 * 1024 * 1024;

  /// "path|size|modified" -> reference, so unchanged files are not re-hashed.
  final Map<String, String> _refByStat = {};
  final Map<String, String> _pathByRef = {};
  final Set<String> _uploaded = {};
  Directory? _dir;

  String? get _uid => _client.auth.currentUser?.id;

  Future<Directory> _syncedDir() async {
    final cached = _dir;
    if (cached != null) return cached;
    final docs = await getApplicationDocumentsDirectory();
    final d = Directory('${docs.path}${Platform.pathSeparator}synced_media');
    if (!await d.exists()) await d.create(recursive: true);
    return _dir = d;
  }

  static String _safeName(String name) => name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  static String _baseName(String path) => path.split(RegExp(r'[\\/]')).last;

  /// 64-bit FNV-1a over file contents.
  static String _hashBytes(Uint8List bytes) {
    var h = 0xcbf29ce484222325;
    for (final b in bytes) {
      h ^= b;
      h *= 0x100000001b3;
    }
    return h.toUnsigned(64).toRadixString(16);
  }

  @override
  Future<String?> refFor(String localPath) async {
    try {
      final file = File(localPath);
      if (!await file.exists()) return null;

      // A file we downloaded is already named after its reference.
      final dir = await _syncedDir();
      if (file.parent.path == dir.path) return _baseName(localPath);

      final stat = await file.stat();
      if (stat.size > maxBytes) {
        debugPrint('Flow sync: skipping ${_baseName(localPath)} (${stat.size} bytes > 20 MB)');
        return null;
      }
      final statKey = '$localPath|${stat.size}|${stat.modified.millisecondsSinceEpoch}';
      final known = _refByStat[statKey];
      if (known != null) return known;

      final ref = '${_hashBytes(await file.readAsBytes())}-${_safeName(_baseName(localPath))}';
      _refByStat[statKey] = ref;
      _pathByRef[ref] = localPath;
      return ref;
    } catch (e) {
      debugPrint('Flow sync: refFor failed: $e');
      return null;
    }
  }

  Future<bool> _existsRemotely(String uid, String ref) async {
    final found = await _client.storage
        .from(_bucket)
        .list(path: uid, searchOptions: SearchOptions(search: ref, limit: 10));
    return found.any((o) => o.name == ref);
  }

  @override
  Future<bool> ensureUploaded(String ref) async {
    if (_uploaded.contains(ref)) return true;
    final uid = _uid;
    if (uid == null) return false;
    try {
      if (await _existsRemotely(uid, ref)) {
        _uploaded.add(ref);
        return true;
      }
      final path = _pathByRef[ref];
      if (path == null || !await File(path).exists()) return false;
      await _client.storage.from(_bucket).upload(
            '$uid/$ref',
            File(path),
            fileOptions: const FileOptions(upsert: true),
          );
      _uploaded.add(ref);
      return true;
    } catch (e) {
      debugPrint('Flow sync: upload of $ref failed: $e');
      return false;
    }
  }

  @override
  Future<String?> localPathFor(String ref) async {
    try {
      final own = _pathByRef[ref];
      if (own != null && await File(own).exists()) return own;

      final dir = await _syncedDir();
      final target = File('${dir.path}${Platform.pathSeparator}$ref');
      if (await target.exists()) {
        _pathByRef[ref] = target.path;
        return target.path;
      }
      final uid = _uid;
      if (uid == null) return null;
      final bytes = await _client.storage.from(_bucket).download('$uid/$ref');
      final tmp = File('${target.path}.part');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(target.path);
      _pathByRef[ref] = target.path;
      _uploaded.add(ref);
      return target.path;
    } catch (e) {
      debugPrint('Flow sync: download of $ref failed: $e');
      return null;
    }
  }
}
