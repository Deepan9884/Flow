import 'package:flutter_test/flutter_test.dart';
import 'package:flow_todo/features/cloud/sync/sync_engine.dart';
import 'package:flow_todo/features/cloud/sync/sync_models.dart';
import 'package:flow_todo/features/cloud/sync/sync_state.dart';

class FakeRemote implements RemoteStore {
  @override
  String? userId = 'user-1';
  final Map<String, RemoteRecord> rows = {};
  int _clock = 0;
  int upsertedRecords = 0;
  bool offline = false;

  String _stamp() => DateTime.utc(2026, 1, 1).add(Duration(milliseconds: ++_clock)).toIso8601String();

  @override
  Future<List<RemoteRecord>> pull({String? since, int limit = 500}) async {
    if (offline) throw Exception('SocketException: Failed host lookup');
    final list = rows.values.where((r) => since == null || r.updatedAt!.compareTo(since) >= 0).toList()
      ..sort((a, b) => a.updatedAt!.compareTo(b.updatedAt!));
    return list.take(limit).toList();
  }

  @override
  Future<void> upsert(List<RemoteRecord> records) async {
    if (offline) throw Exception('SocketException: Failed host lookup');
    for (final r in records) {
      upsertedRecords++;
      rows['${r.kind}|${r.id}'] = RemoteRecord(
        kind: r.kind,
        id: r.id,
        data: r.deleted ? null : r.data,
        deleted: r.deleted,
        updatedAt: _stamp(),
      );
    }
  }
}

/// In-memory stand-in for a local store (tasks, categories...).
class FakeKind implements SyncKind {
  FakeKind(this.name, {this.timestamped = true, this.mediaFields = const []});
  @override
  final String name;
  @override
  final List<String> mediaFields;
  final bool timestamped;
  final Map<String, Map<String, dynamic>> store = {};
  int changedCalls = 0;

  @override
  Future<Map<String, SyncItem>> readLocal() async => {
        for (final e in store.entries)
          e.key: SyncItem(Map<String, dynamic>.from(e.value),
              changedAtMs: timestamped ? (e.value['u'] as num?)?.toInt() : null),
      };

  @override
  Future<void> applyRemote(String id, Map<String, dynamic> json) async {
    final existing = store[id];
    final merged = Map<String, dynamic>.from(json);
    for (final f in mediaFields) {
      if (!json.containsKey(f) && existing != null) merged[f] = existing[f]; // keep local file
    }
    store[id] = merged;
  }

  @override
  Future<void> deleteLocal(String id) async => store.remove(id);

  @override
  Future<void> onChanged() async => changedCalls++;

  void put(String id, Map<String, dynamic> v) => store[id] = v;
}

class FakeMedia implements MediaStore {
  final Map<String, String> downloadable = {}; // ref -> local path
  final Set<String> uploaded = {};
  @override
  Future<String?> refFor(String localPath) async => 'ref:$localPath';
  @override
  Future<bool> ensureUploaded(String ref) async {
    uploaded.add(ref);
    return true;
  }

  @override
  Future<String?> localPathFor(String ref) async => downloadable[ref];
}

class Device {
  Device(this.remote, {int now = 1000, bool Function()? ready, MediaStore? media})
      : tasks = FakeKind('task', mediaFields: const ['wallpaperPath']),
        categories = FakeKind('category', timestamped: false) {
    this.now = now;
    engine = SyncEngine(
      remote: remote,
      kinds: [tasks, categories],
      stateStore: MemorySyncStateStore(),
      media: media ?? const NoMedia(),
      now: () => DateTime.fromMillisecondsSinceEpoch(this.now),
      localReady: () async => ready?.call() ?? true,
    );
  }
  final FakeRemote remote;
  final FakeKind tasks;
  final FakeKind categories;
  late final SyncEngine engine;
  late int now;
  Future<void> sync() => engine.sync();
}

void main() {
  late FakeRemote cloud;
  late Device phone;
  late Device desktop;

  setUp(() {
    cloud = FakeRemote();
    phone = Device(cloud);
    desktop = Device(cloud);
  });

  test('a new task on one device appears on the other', () async {
    phone.tasks.put('t1', {'title': 'Buy milk', 'u': 10});
    await phone.sync();
    await desktop.sync();
    expect(desktop.tasks.store['t1']?['title'], 'Buy milk');
    expect(desktop.tasks.changedCalls, 1);
  });

  test('edits propagate and settled data does not echo forever', () async {
    phone.tasks.put('t1', {'title': 'A', 'u': 10});
    await phone.sync();
    await desktop.sync();

    desktop.tasks.put('t1', {'title': 'B', 'u': 20});
    await desktop.sync();
    await phone.sync();
    expect(phone.tasks.store['t1']!['title'], 'B');

    final pushed = cloud.upsertedRecords;
    await phone.sync();
    await desktop.sync();
    await phone.sync();
    expect(cloud.upsertedRecords, pushed, reason: 'nothing changed, nothing should be uploaded');
  });

  test('deleting on one device deletes on the other (tombstone)', () async {
    phone.tasks.put('t1', {'title': 'A', 'u': 10});
    await phone.sync();
    await desktop.sync();
    expect(desktop.tasks.store, contains('t1'));

    phone.tasks.store.remove('t1');
    await phone.sync();
    await desktop.sync();
    expect(desktop.tasks.store, isNot(contains('t1')));
    expect(cloud.rows['task|t1']!.deleted, isTrue);
  });

  test('conflicting offline edits: the newer edit wins on both devices', () async {
    phone.tasks.put('t1', {'title': 'base', 'u': 10});
    await phone.sync();
    await desktop.sync();

    phone.tasks.put('t1', {'title': 'phone edit', 'u': 50});
    desktop.tasks.put('t1', {'title': 'desktop edit', 'u': 90});
    await phone.sync();
    await desktop.sync();
    await phone.sync();

    expect(phone.tasks.store['t1']!['title'], 'desktop edit');
    expect(desktop.tasks.store['t1']!['title'], 'desktop edit');
  });

  test('an edit newer than a remote delete survives and is re-uploaded', () async {
    phone.tasks.put('t1', {'title': 'A', 'u': 10});
    await phone.sync();
    await desktop.sync();

    phone.now = 100;
    phone.tasks.store.remove('t1');
    await phone.sync(); // tombstone at server time ~ 2026-01-01

    // Desktop edited it "after" that moment by its own record clock.
    final tomb = cloud.rows['task|t1']!;
    desktop.tasks.put('t1', {'title': 'edited later', 'u': tomb.serverMs + 5000});
    await desktop.sync();
    await phone.sync();
    expect(phone.tasks.store['t1']?['title'], 'edited later');
  });

  test('first sync merges both sides and never deletes anything', () async {
    phone.tasks.put('p1', {'title': 'phone only', 'u': 1});
    desktop.tasks.put('d1', {'title': 'desktop only', 'u': 2});
    await phone.sync();
    await desktop.sync();
    await phone.sync();
    expect(phone.tasks.store.keys.toSet(), {'p1', 'd1'});
    expect(desktop.tasks.store.keys.toSet(), {'p1', 'd1'});
  });

  test('identical default records on two fresh devices do not duplicate or loop', () async {
    for (final d in [phone, desktop]) {
      d.categories.put('work', {'name': 'Work', 'color': 1});
    }
    await phone.sync();
    await desktop.sync();
    await phone.sync();
    expect(phone.categories.store.length, 1);
    expect(desktop.categories.store.length, 1);
    final pushed = cloud.upsertedRecords;
    await desktop.sync();
    expect(cloud.upsertedRecords, pushed);
  });

  test('records without timestamps are detected by content change', () async {
    phone.categories.put('c1', {'name': 'Work', 'color': 1});
    await phone.sync();
    await desktop.sync();
    phone.now = 5000;
    phone.categories.put('c1', {'name': 'Work', 'color': 2});
    await phone.sync();
    await desktop.sync();
    expect(desktop.categories.store['c1']!['color'], 2);
  });

  test('mass-delete guard pauses sync instead of wiping the cloud', () async {
    for (var i = 0; i < 40; i++) {
      phone.tasks.put('t$i', {'title': 'task $i', 'u': i});
    }
    await phone.sync();

    phone.tasks.store.clear(); // e.g. local data lost
    await phone.sync();
    expect(phone.engine.status.value.phase, SyncPhase.attention);
    expect(phone.engine.status.value.blockedDeletions, 40);
    expect(cloud.rows.values.where((r) => r.deleted), isEmpty);

    await phone.engine.restoreMissingFromCloud();
    expect(phone.tasks.store.length, 40);
    expect(phone.engine.status.value.phase, SyncPhase.idle);
  });

  test('confirming the mass delete pushes the tombstones', () async {
    for (var i = 0; i < 40; i++) {
      phone.tasks.put('t$i', {'title': 'task $i', 'u': i});
    }
    await phone.sync();
    phone.tasks.store.clear();
    await phone.sync();
    await phone.engine.confirmMassDelete();
    expect(cloud.rows.values.where((r) => r.deleted).length, 40);
  });

  test('sync is skipped entirely when local storage is not ready', () async {
    var ready = true;
    final d = Device(cloud, ready: () => ready);
    d.tasks.put('t1', {'title': 'A', 'u': 1});
    await d.sync();
    ready = false;
    d.tasks.store.clear(); // looks like everything was deleted
    await d.sync();
    expect(d.engine.status.value.phase, SyncPhase.error);
    expect(cloud.rows['task|t1']!.deleted, isFalse);
  });

  test('signed out does nothing; switching account starts clean', () async {
    cloud.userId = null;
    phone.tasks.put('t1', {'title': 'A', 'u': 1});
    await phone.sync();
    expect(phone.engine.status.value.phase, SyncPhase.signedOut);
    expect(cloud.rows, isEmpty);

    cloud.userId = 'user-1';
    await phone.sync();
    expect(cloud.rows, isNotEmpty);

    // Another account signs in on the same device: old state must not make
    // the engine believe the new account's missing records were deleted.
    cloud.rows.clear();
    cloud.userId = 'user-2';
    await phone.sync();
    expect(cloud.rows.values.where((r) => r.deleted), isEmpty);
    expect(phone.tasks.store, contains('t1'));
  });

  test('offline errors are reported and recover on the next sync', () async {
    phone.tasks.put('t1', {'title': 'A', 'u': 1});
    cloud.offline = true;
    await phone.sync();
    expect(phone.engine.status.value.phase, SyncPhase.offline);
    cloud.offline = false;
    await phone.sync();
    expect(phone.engine.status.value.phase, SyncPhase.idle);
    expect(cloud.rows, contains('task|t1'));
  });

  test('unknown record kinds from a newer app are ignored', () async {
    cloud.rows['future|x'] = RemoteRecord(
        kind: 'future', id: 'x', data: {'v': {'a': 1}, 't': 1}, updatedAt: '2026-01-01T00:00:00.001Z');
    await phone.sync();
    expect(phone.engine.status.value.phase, SyncPhase.idle);
  });

  group('media', () {
    test('local paths are replaced by references and the file is uploaded', () async {
      final media = FakeMedia();
      final d = Device(cloud, media: media);
      d.tasks.put('t1', {'title': 'A', 'u': 1, 'wallpaperPath': '/local/a.jpg'});
      await d.sync();
      final v = cloud.rows['task|t1']!.data!['v'] as Map;
      expect(v.containsKey('wallpaperPath'), isFalse);
      expect(v['wallpaperPathRef'], 'ref:/local/a.jpg');
      expect(media.uploaded, contains('ref:/local/a.jpg'));
    });

    test('a file that fails to download is not mistaken for a removal', () async {
      final mediaA = FakeMedia();
      final a = Device(cloud, media: mediaA);
      a.tasks.put('t1', {'title': 'A', 'u': 1, 'wallpaperPath': '/a/pic.jpg'});
      await a.sync();

      final mediaB = FakeMedia(); // cannot download yet
      final b = Device(cloud, media: mediaB);
      await b.sync();
      expect(b.tasks.store['t1']!['title'], 'A');

      b.tasks.put('t1', {...b.tasks.store['t1']!, 'u': 5, 'title': 'A2'});
      await b.sync();
      final v = cloud.rows['task|t1']!.data!['v'] as Map;
      expect(v['wallpaperPathRef'], 'ref:/a/pic.jpg', reason: 'the reference must survive');

      mediaB.downloadable['ref:/a/pic.jpg'] = '/b/pic.jpg';
      await b.sync();
      expect(b.tasks.store['t1']!['wallpaperPath'], '/b/pic.jpg');
    });

    test('a download that keeps failing does not rewrite or reload every sync', () async {
      final a = Device(cloud, media: FakeMedia());
      a.tasks.put('t1', {'title': 'A', 'u': 1, 'wallpaperPath': '/a/pic.jpg'});
      await a.sync();

      final b = Device(cloud, media: FakeMedia()); // never able to download
      await b.sync();
      final reloadsAfterFirst = b.tasks.changedCalls;
      for (var i = 0; i < 5; i++) {
        await b.sync();
      }
      expect(b.tasks.changedCalls, reloadsAfterFirst, reason: 'no UI reload while nothing changed');
      expect(b.tasks.store['t1']!['title'], 'A');
    });

    test('clearing the wallpaper on one device clears it on the other', () async {
      final m = FakeMedia()..downloadable['ref:/a/pic.jpg'] = '/b/pic.jpg';
      final a = Device(cloud, media: FakeMedia());
      final b = Device(cloud, media: m);
      a.tasks.put('t1', {'title': 'A', 'u': 1, 'wallpaperPath': '/a/pic.jpg'});
      await a.sync();
      await b.sync();
      expect(b.tasks.store['t1']!['wallpaperPath'], '/b/pic.jpg');

      a.tasks.put('t1', {'title': 'A', 'u': 9});
      await a.sync();
      await b.sync();
      expect(b.tasks.store['t1']!['wallpaperPath'], isNull);
    });
  });

  group('normalizeJson', () {
    test('key order and 1 vs 1.0 do not change the hash', () {
      final a = normalizeJson({'b': 1, 'a': 2.0}) as Map<String, dynamic>;
      final b = normalizeJson({'a': 2, 'b': 1.0}) as Map<String, dynamic>;
      expect(hashJson(a), hashJson(b));
    });

    test('zone-less date-times become UTC instants', () {
      final local = DateTime(2026, 5, 1, 9, 30);
      final out = normalizeJson({'d': local.toIso8601String()}) as Map;
      expect(out['d'], local.toUtc().toIso8601String());
      expect(DateTime.parse(out['d'] as String).isAtSameMomentAs(local), isTrue);
    });
  });
}
