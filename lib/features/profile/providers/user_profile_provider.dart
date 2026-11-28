import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../models/user_profile.dart';
import '../services/user_profile_service.dart';

class UserProfileNotifier extends StateNotifier<UserProfile> {
  UserProfileNotifier() : super(const UserProfile()) {
    load();
  }

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  Future<void> load() async {
    final profile = await UserProfileService.loadProfile();
    state = profile;

    // Auto-fetch GitHub repositories if none cached yet
    if (profile.repositories.isEmpty && profile.githubUsername.isNotEmpty) {
      fetchFromGitHub(silent: true);
    }
  }

  Future<void> updateName(String name) async {
    final updated = state.copyWith(name: name.trim());
    state = updated;
    await UserProfileService.saveProfile(updated);
  }

  Future<void> updateGithubUsername(String username) async {
    final updated = state.copyWith(githubUsername: username.trim());
    state = updated;
    await UserProfileService.saveProfile(updated);
  }

  Future<void> updateSelectedRepo(String repoName) async {
    final updated = state.copyWith(selectedRepo: repoName.trim());
    state = updated;
    await UserProfileService.saveProfile(updated);
  }

  Future<void> addTrackedProject(String repoName) async {
    final clean = repoName.trim();
    if (clean.isEmpty) return;
    if (!state.trackedProjects.any((p) => p.toLowerCase() == clean.toLowerCase())) {
      final updatedList = [...state.trackedProjects, clean];
      final updated = state.copyWith(trackedProjects: updatedList);
      state = updated;
      await UserProfileService.saveProfile(updated);
    }
  }

  Future<void> removeTrackedProject(String repoName) async {
    final clean = repoName.trim().toLowerCase();
    final updatedList = state.trackedProjects.where((p) => p.toLowerCase() != clean).toList();
    final updated = state.copyWith(trackedProjects: updatedList);
    state = updated;
    await UserProfileService.saveProfile(updated);
  }

  Future<bool> pickLocalAvatar() async {
    final path = await UserProfileService.pickAvatarImage();
    if (path != null) {
      final updated = state.copyWith(avatarLocalPath: path);
      state = updated;
      await UserProfileService.saveProfile(updated);
      return true;
    }
    return false;
  }

  Future<void> useGitHubAvatar() async {
    final updated = state.copyWith(clearAvatarLocalPath: true);
    state = updated;
    await UserProfileService.saveProfile(updated);
  }

  Future<void> removeAvatar() async {
    final updated = state.copyWith(
      avatarUrl: '',
      clearAvatarLocalPath: true,
    );
    state = updated;
    await UserProfileService.saveProfile(updated);
  }

  Future<Map<String, dynamic>> fetchFromGitHub({
    String? username,
    bool silent = false,
  }) async {
    final targetUser = (username ?? state.githubUsername).trim();
    if (targetUser.isEmpty) {
      return {'success': false, 'error': 'GitHub username cannot be empty'};
    }

    _isLoading = true;
    if (!silent) {
      // Trigger temporary state notification if needed
    }

    try {
      final res = await UserProfileService.fetchGitHubData(
        targetUser,
        currentProfile: state,
      );

      if (res['success'] == true && res['profile'] is UserProfile) {
        final profile = res['profile'] as UserProfile;
        state = profile;

        return res;
      } else {
        return res;
      }
    } catch (e) {
      debugPrint('UserProfileNotifier fetchFromGitHub error: $e');
      return {'success': false, 'error': e.toString()};
    } finally {
      _isLoading = false;
    }
  }
}

final userProfileProvider = StateNotifierProvider<UserProfileNotifier, UserProfile>((ref) {
  return UserProfileNotifier();
});
