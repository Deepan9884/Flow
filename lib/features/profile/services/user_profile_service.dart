import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../ai/services/ai_storage_service.dart';
import '../models/user_profile.dart';

class UserProfileService {
  static const _fileName = 'flow_user_profile.json';
  static UserProfile? _cachedProfile;

  static final HttpClient _httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);

  /// Loads the persisted user profile from local JSON file
  static Future<UserProfile> loadProfile() async {
    if (_cachedProfile != null) return _cachedProfile!;

    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_fileName');
      if (await file.exists()) {
        final content = await file.readAsString();
        final json = jsonDecode(content) as Map<String, dynamic>;
        _cachedProfile = UserProfile.fromJson(json);
        return _cachedProfile!;
      }
    } catch (e) {
      debugPrint('Error loading user profile: $e');
    }

    _cachedProfile = const UserProfile();
    return _cachedProfile!;
  }

  /// Persists the user profile to local JSON storage
  static Future<void> saveProfile(UserProfile profile) async {
    _cachedProfile = profile;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_fileName');
      await file.writeAsString(jsonEncode(profile.toJson()));

      // Also synchronize user name with AI configuration
      if (profile.name.trim().isNotEmpty) {
        final currentAiConfig = await AiStorageService.loadConfig();
        if (currentAiConfig.userName != profile.name.trim()) {
          await AiStorageService.saveConfig(
            currentAiConfig.copyWith(userName: profile.name.trim()),
          );
        }
      }
    } catch (e) {
      debugPrint('Error saving user profile: $e');
    }
  }

  /// Fetches public profile details and all public repositories from GitHub API
  static Future<Map<String, dynamic>> fetchGitHubData(
    String username, {
    UserProfile? currentProfile,
  }) async {
    final cleanUsername = username.trim();
    if (cleanUsername.isEmpty) {
      return {'success': false, 'error': 'GitHub username cannot be empty'};
    }

    final base = currentProfile ?? await loadProfile();

    try {
      // 1. Fetch User Profile
      final userUri = Uri.parse('https://api.github.com/users/$cleanUsername');
      final userReq = await _httpClient.getUrl(userUri);
      userReq.headers.set('User-Agent', 'Flow-App/1.0 (Android)');
      userReq.headers.set('Accept', 'application/vnd.github.v3+json');

      final userRes = await userReq.close();
      if (userRes.statusCode != 200) {
        return {
          'success': false,
          'error': 'GitHub user not found or rate-limited (HTTP ${userRes.statusCode})',
        };
      }

      final userBody = await userRes.transform(utf8.decoder).join();
      final Map<String, dynamic> userJson = jsonDecode(userBody) as Map<String, dynamic>;

      final ghName = (userJson['name'] as String?)?.trim();
      final ghBio = (userJson['bio'] as String?)?.trim() ?? '';
      final ghAvatar = (userJson['avatar_url'] as String?)?.trim() ?? '';
      final publicRepos = userJson['public_repos'] as int? ?? 0;
      final followers = userJson['followers'] as int? ?? 0;
      final following = userJson['following'] as int? ?? 0;

      // 2. Fetch User Repositories (sorted by recently updated, up to 100)
      final reposUri = Uri.parse('https://api.github.com/users/$cleanUsername/repos?sort=updated&per_page=100');
      final reposReq = await _httpClient.getUrl(reposUri);
      reposReq.headers.set('User-Agent', 'Flow-App/1.0 (Android)');
      reposReq.headers.set('Accept', 'application/vnd.github.v3+json');

      final reposRes = await reposReq.close();
      final List<GitHubRepoItem> repoList = [];

      if (reposRes.statusCode == 200) {
        final reposBody = await reposRes.transform(utf8.decoder).join();
        final List<dynamic> reposJson = jsonDecode(reposBody) as List<dynamic>;

        for (final item in reposJson) {
          if (item is Map<String, dynamic>) {
            repoList.add(GitHubRepoItem.fromGitHubApi(item));
          }
        }
      }

      // Determine selected repo
      String selectedRepo = base.selectedRepo;
      if (repoList.isNotEmpty) {
        final hasCurrent = repoList.any((r) => r.name.toLowerCase() == selectedRepo.toLowerCase());
        if (!hasCurrent) {
          // If Flow exists, choose Flow, otherwise choose the first updated repo
          final flowRepo = repoList.where((r) => r.name.toLowerCase() == 'flow').firstOrNull;
          selectedRepo = flowRepo?.name ?? repoList.first.name;
        }
      }

      final updatedProfile = base.copyWith(
        name: (base.name == 'Flow User' || base.name.isEmpty)
            ? (ghName?.isNotEmpty == true ? ghName! : cleanUsername)
            : base.name,
        githubUsername: cleanUsername,
        bio: ghBio.isNotEmpty ? ghBio : base.bio,
        avatarUrl: ghAvatar.isNotEmpty ? ghAvatar : base.avatarUrl,
        publicReposCount: publicRepos,
        followersCount: followers,
        followingCount: following,
        selectedRepo: selectedRepo,
        repositories: repoList,
        lastSyncedAt: DateTime.now(),
      );

      await saveProfile(updatedProfile);

      return {
        'success': true,
        'profile': updatedProfile,
        'reposCount': repoList.length,
      };
    } catch (e) {
      debugPrint('Error fetching GitHub data: $e');
      return {
        'success': false,
        'error': e.toString(),
      };
    }
  }

  /// Opens file picker to pick an image from local storage and persists it
  static Future<String?> pickAvatarImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );

      if (result != null && result.files.isNotEmpty && result.files.first.path != null) {
        final originalFile = File(result.files.first.path!);
        if (await originalFile.exists()) {
          final dir = await getApplicationDocumentsDirectory();
          final ext = result.files.first.extension ?? 'jpg';
          final targetFile = File('${dir.path}/flow_avatar_${DateTime.now().millisecondsSinceEpoch}.$ext');
          await originalFile.copy(targetFile.path);
          return targetFile.path;
        }
      }
    } catch (e) {
      debugPrint('Error picking avatar image: $e');
    }
    return null;
  }

  /// Maps programming languages to recognizable GitHub badge colors
  static Color getLanguageColor(String language) {
    switch (language.toLowerCase()) {
      case 'dart':
        return const Color(0xFF00B4AB);
      case 'javascript':
        return const Color(0xFFF1E05A);
      case 'typescript':
        return const Color(0xFF3178C6);
      case 'python':
        return const Color(0xFF3572A5);
      case 'html':
        return const Color(0xFFE34C26);
      case 'css':
        return const Color(0xFF563D7C);
      case 'java':
        return const Color(0xFFB07219);
      case 'kotlin':
        return const Color(0xFFA97BFF);
      case 'swift':
        return const Color(0xFFF05138);
      case 'rust':
        return const Color(0xFFDEA584);
      case 'go':
        return const Color(0xFF00ADD8);
      case 'c++':
      case 'cpp':
        return const Color(0xFFF34B7D);
      case 'c#':
      case 'csharp':
        return const Color(0xFF178600);
      case 'php':
        return const Color(0xFF4F5D95);
      case 'ruby':
        return const Color(0xFF701516);
      default:
        return const Color(0xFF8B949E);
    }
  }
}
