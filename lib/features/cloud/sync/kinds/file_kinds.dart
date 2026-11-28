import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../core/db/fast_hash.dart';
import '../../../ai/models/chat_session.dart';
import '../../../ai/providers/ai_chat_provider.dart';
import '../../../ai/services/ai_storage_service.dart';
import '../../../coding/models/coding_stats.dart';
import '../../../coding/providers/coding_provider.dart';
import '../../../coding/services/coding_storage_service.dart';
import '../../../profile/models/user_profile.dart';
import '../../../profile/providers/user_profile_provider.dart';
import '../../../profile/services/user_profile_service.dart';
import '../sync_models.dart';

// ---------------------------------------------------------------------------
// Profile. Repository lists and follower counts are a GitHub cache that each
// device refreshes itself, so only the user's own choices are synced.
// ---------------------------------------------------------------------------

class ProfileKind implements SyncKind {
  ProfileKind(this.ref);
  final Ref ref;

  static const id = 'main';
  static const _deviceOnly = [
    'repositories',
    'publicReposCount',
    'followersCount',
    'followingCount',
    'lastSyncedAt',
  ];

  @override
  String get name => 'profile';

  @override
  List<String> get mediaFields => const ['avatarLocalPath'];

  @override
  Future<Map<String, SyncItem>> readLocal() async {
    final p = await UserProfileService.loadProfile();
    final json = plainJson(p.toJson());
    for (final k in _deviceOnly) {
      json.remove(k);
    }
    return {id: SyncItem(json)};
  }

  @override
  Future<void> applyRemote(String _, Map<String, dynamic> json) async {
    final current = plainJson((await UserProfileService.loadProfile()).toJson());
    // Keys absent from [json] (cache fields, or an avatar that is still
    // downloading) keep the device's own value.
    final merged = UserProfile.fromJson({...current, ...json});
    await UserProfileService.saveProfile(merged);
  }

  @override
  Future<void> deleteLocal(String id) async {}

  @override
  Future<void> onChanged() => ref.read(userProfileProvider.notifier).load();
}

// ---------------------------------------------------------------------------
// Coding: hand-logged practice entries are user data and sync one by one, so a
// stats refresh on another device can never overwrite them.
// ---------------------------------------------------------------------------

String _practiceId(PracticeEntry e) =>
    fastHash('${e.platformId}|${e.at.toUtc().microsecondsSinceEpoch}|${e.title}').toRadixString(16);

class PracticeKind implements SyncKind {
  PracticeKind(this.ref);
  final Ref ref;

  @override
  String get name => 'practice';
  @override
  List<String> get mediaFields => const [];

  @override
  Future<Map<String, SyncItem>> readLocal() async {
    final data = await CodingStorageService.loadData();
    return {
      for (final e in data.practiceLog)
        _practiceId(e): SyncItem(plainJson(e.toJson()), changedAtMs: e.at.millisecondsSinceEpoch),
    };
  }

  @override
  Future<void> applyRemote(String id, Map<String, dynamic> json) async {
    final data = await CodingStorageService.loadData();
    final entry = PracticeEntry.fromJson(json);
    final log = [for (final e in data.practiceLog) if (_practiceId(e) != id) e, entry]
      ..sort((a, b) => b.at.compareTo(a.at)); // newest first
    await CodingStorageService.saveData(data.copyWith(practiceLog: log));
  }

  @override
  Future<void> deleteLocal(String id) async {
    final data = await CodingStorageService.loadData();
    await CodingStorageService.saveData(
      data.copyWith(practiceLog: data.practiceLog.where((e) => _practiceId(e) != id).toList()),
    );
  }

  @override
  Future<void> onChanged() => ref.read(codingProfileProvider.notifier).reload();
}

/// Handles, fetched stats and daily history (everything except practice).
class CodingKind implements SyncKind {
  CodingKind(this.ref);
  final Ref ref;

  static const id = 'main';

  @override
  String get name => 'coding';
  @override
  List<String> get mediaFields => const [];

  @override
  Future<Map<String, SyncItem>> readLocal() async {
    final data = await CodingStorageService.loadData();
    final json = plainJson(data.toJson())..remove('practiceLog');
    return {id: SyncItem(json, changedAtMs: data.lastUpdated?.millisecondsSinceEpoch)};
  }

  @override
  Future<void> applyRemote(String _, Map<String, dynamic> json) async {
    final data = await CodingStorageService.loadData();
    final merged = CodingProfileData.fromJson({
      ...json,
      'practiceLog': data.practiceLog.map((e) => e.toJson()).toList(),
    });
    await CodingStorageService.saveData(merged);
  }

  @override
  Future<void> deleteLocal(String id) async {}

  @override
  Future<void> onChanged() => ref.read(codingProfileProvider.notifier).reload();
}

// ---------------------------------------------------------------------------
// Flow AI conversations. Chats without a user message (the auto-created
// welcome briefing) are skipped, otherwise every device would create its own.
// ---------------------------------------------------------------------------

class AiSessionKind implements SyncKind {
  AiSessionKind(this.ref);
  final Ref ref;

  @override
  String get name => 'ai_session';
  @override
  List<String> get mediaFields => const [];

  @override
  Future<Map<String, SyncItem>> readLocal() async {
    final sessions = await AiStorageService.loadSessions();
    return {
      for (final s in sessions.where((s) => s.messages.any((m) => m.role == 'user')))
        s.id: SyncItem(plainJson(s.toJson()), changedAtMs: s.updatedAt.millisecondsSinceEpoch),
    };
  }

  @override
  Future<void> applyRemote(String id, Map<String, dynamic> json) async {
    final sessions = await AiStorageService.loadSessions();
    final incoming = ChatSession.fromJson(json);
    final others = sessions.where((s) => s.id != id).toList();
    final all = [...others, incoming]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    await AiStorageService.saveSessions(all);
  }

  @override
  Future<void> deleteLocal(String id) async {
    final sessions = await AiStorageService.loadSessions();
    await AiStorageService.saveSessions(sessions.where((s) => s.id != id).toList());
  }

  @override
  Future<void> onChanged() => ref.read(aiChatProvider.notifier).reloadSessions();
}
