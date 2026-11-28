import 'dart:io';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../core/theme/theme_provider.dart';
import '../../coding/models/coding_stats.dart';
import '../../coding/providers/coding_provider.dart';
import '../../tasks/providers/task_provider.dart';
import '../models/user_profile.dart';
import '../providers/user_profile_provider.dart';
import '../widgets/github_sync_card.dart';
import '../../../widgets/flow_toast.dart';
import '../../../widgets/wallpaper_contrast.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late TextEditingController _nameController;
  late TextEditingController _githubController;
  late TextEditingController _leetCodeController;
  late TextEditingController _codeChefController;
  late TextEditingController _hackerRankController;
  bool _isFetchingGitHub = false;
  bool _isFetchingLeetCode = false;
  bool _isFetchingCodeChef = false;
  bool _isFetchingHackerRank = false;
  bool _isFetchingAllPlatforms = false;
  bool _isEditingName = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(userProfileProvider);
    final codingData = ref.read(codingProfileProvider);
    _nameController = TextEditingController(text: profile.name);
    _githubController = TextEditingController(text: profile.githubUsername);
    _leetCodeController = TextEditingController(text: codingData.leetCode.handle);
    _codeChefController = TextEditingController(text: codingData.codeChef.handle);
    _hackerRankController = TextEditingController(text: codingData.hackerRank.handle);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _githubController.dispose();
    _leetCodeController.dispose();
    _codeChefController.dispose();
    _hackerRankController.dispose();
    super.dispose();
  }

  Future<void> _handleFetchGitHub() async {
    if (_isFetchingGitHub) return;
    setState(() => _isFetchingGitHub = true);

    final username = _githubController.text.trim();
    final res = await ref.read(userProfileProvider.notifier).fetchFromGitHub(username: username);

    if (mounted) {
      setState(() => _isFetchingGitHub = false);
      final success = res['success'] == true;
      if (success) {
        final profile = ref.read(userProfileProvider);
        _nameController.text = profile.name;
        _githubController.text = profile.githubUsername;

        flowToast('Fetched GitHub profile & ${profile.repositories.length} repositories! 🐙', type: FlowToastType.success);
      } else {
        flowToast(res['error'] ?? 'Could not fetch GitHub profile', type: FlowToastType.error);
      }
    }
  }

  Future<void> _handleFetchLeetCode() async {
    if (_isFetchingLeetCode) return;
    setState(() => _isFetchingLeetCode = true);
    final handle = _leetCodeController.text.trim();
    final res = await ref.read(codingProfileProvider.notifier).fetchLeetCode(handle);
    if (mounted) {
      setState(() => _isFetchingLeetCode = false);
      if (res['success'] == true) {
        final stats = res['stats'] as PlatformStats;
        flowToast('Synced LeetCode: ${stats.totalSolved} solved (${stats.badgeOrRank})! ⚡', type: FlowToastType.success);
      } else {
        flowToast(res['error'] ?? 'Could not fetch LeetCode data', type: FlowToastType.error);
      }
    }
  }

  Future<void> _handleFetchCodeChef() async {
    if (_isFetchingCodeChef) return;
    setState(() => _isFetchingCodeChef = true);
    final handle = _codeChefController.text.trim();
    final res = await ref.read(codingProfileProvider.notifier).fetchCodeChef(handle);
    if (mounted) {
      setState(() => _isFetchingCodeChef = false);
      if (res['success'] == true) {
        final stats = res['stats'] as PlatformStats;
        flowToast('Synced CodeChef: ${stats.totalSolved} solved (Rating: ${stats.rating ?? '—'})! 👨‍🍳', type: FlowToastType.success);
      } else {
        flowToast(res['error'] ?? 'Could not fetch CodeChef data', type: FlowToastType.error);
      }
    }
  }

  Future<void> _handleFetchHackerRank() async {
    if (_isFetchingHackerRank) return;
    setState(() => _isFetchingHackerRank = true);
    final handle = _hackerRankController.text.trim();
    final res = await ref.read(codingProfileProvider.notifier).fetchHackerRank(handle);
    if (mounted) {
      setState(() => _isFetchingHackerRank = false);
      if (res['success'] == true) {
        flowToast('HackerRank profile verified! 🎖️', type: FlowToastType.success);
      } else {
        flowToast(res['error'] ?? 'Could not fetch HackerRank data', type: FlowToastType.error);
      }
    }
  }

  Future<void> _handleFetchAllCoding() async {
    if (_isFetchingAllPlatforms) return;
    setState(() => _isFetchingAllPlatforms = true);
    final lcHandle = _leetCodeController.text.trim();
    final ccHandle = _codeChefController.text.trim();
    final hrHandle = _hackerRankController.text.trim();
    final results = await ref.read(codingProfileProvider.notifier).fetchAllPlatforms(
      leetcodeUser: lcHandle,
      codechefUser: ccHandle,
      hackerrankUser: hrHandle,
    );
    if (mounted) {
      setState(() => _isFetchingAllPlatforms = false);
      final failed = results.entries.where((e) => e.value['success'] != true).toList();
      final ok = results.length - failed.length;
      final String message;
      if (results.isEmpty) {
        message = 'Enter at least one handle first';
      } else if (failed.isEmpty) {
        message = 'Updated $ok coding platform${ok == 1 ? '' : 's'}';
      } else {
        message = '$ok updated. Failed: ${failed.map((e) => '${e.key} (${e.value['error'] ?? 'error'})').join(', ')}';
      }
      flowToast(message);
    }
  }

  void _showAvatarOptionsSheet(UserProfile profile, bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Change Profile Photo',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF191C1D),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0058BE).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.photo_library_rounded, color: Color(0xFF0058BE)),
                ),
                title: Text(
                  'Upload Photo from Device',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF191C1D),
                  ),
                ),
                subtitle: const Text(
                  'Pick an image from your gallery',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 12),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final success = await ref.read(userProfileProvider.notifier).pickLocalAvatar();
                  if (success && mounted) {
                    flowToast('Profile photo updated! 📸', type: FlowToastType.success);
                  }
                },
              ),
              if (profile.avatarUrl.isNotEmpty)
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF238636).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.account_circle_rounded, color: Color(0xFF238636)),
                  ),
                  title: Text(
                    'Use GitHub Avatar',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF191C1D),
                    ),
                  ),
                  subtitle: const Text(
                    'Sync photo with your GitHub profile picture',
                    style: TextStyle(fontFamily: 'Inter', fontSize: 12),
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ref.read(userProfileProvider.notifier).useGitHubAvatar();
                    if (mounted) {
                      flowToast('Synced with GitHub avatar! 🐙', type: FlowToastType.success);
                    }
                  },
                ),
              if (profile.avatarLocalPath != null || profile.avatarUrl.isNotEmpty)
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                  ),
                  title: const Text(
                    'Remove Photo',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w600,
                      color: Colors.red,
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ref.read(userProfileProvider.notifier).removeAvatar();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _saveName() {
    final newName = _nameController.text.trim();
    if (newName.isNotEmpty) {
      ref.read(userProfileProvider.notifier).updateName(newName);
    }
    setState(() => _isEditingName = false);
  }

  void _saveGitHubUsername() {
    final newUsername = _githubController.text.trim();
    if (newUsername.isNotEmpty) {
      ref.read(userProfileProvider.notifier).updateGithubUsername(newUsername);
    }
    FocusScope.of(context).unfocus();
  }

  ImageProvider? _getAvatarImage(UserProfile profile) {
    if (profile.avatarLocalPath != null && profile.avatarLocalPath!.isNotEmpty) {
      final file = File(profile.avatarLocalPath!);
      if (file.existsSync()) {
        return FileImage(file);
      }
    }
    if (profile.avatarUrl.isNotEmpty) {
      return NetworkImage(profile.avatarUrl);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeProvider);
    final isDark = theme.isDark;
    final tasks = ref.watch(taskListProvider);
    final profile = ref.watch(userProfileProvider);
    final codingData = ref.watch(codingProfileProvider);

    final total = tasks.length;
    final completed = tasks.where((t) => t.isCompleted).length;
    final open = total - completed;
    final rate = total == 0 ? 0.0 : completed / total;
    final now = DateTime.now();
    final dueToday = tasks
        .where((t) =>
            !t.isCompleted &&
            t.dueDate != null &&
            t.dueDate!.year == now.year &&
            t.dueDate!.month == now.month &&
            t.dueDate!.day == now.day)
        .length;

    final avatarImage = _getAvatarImage(profile);

    return Scaffold(
      backgroundColor: Colors.transparent, // app backdrop (wallpaper) shows through
      appBar: AppBar(
        iconTheme: IconThemeData(
          color: context.backdropText(isDark ? Colors.white : const Color(0xFF191C1D)),
        ),
        title: Text(
          'My Profile',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.bold,
            color: context.backdropText(isDark ? Colors.white : const Color(0xFF191C1D)),
            shadows: context.backdropShadows,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: WallpaperPanel(
        child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          children: [
            // 1. Photo Avatar with Edit Badge
            Center(
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF0058BE).withValues(alpha: 0.6),
                        width: 3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0058BE).withValues(alpha: 0.25),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: CircleAvatar(
                      radius: 52,
                      backgroundColor: isDark ? const Color(0xFF1E1E1E) : const Color(0xFFE8EAED),
                      backgroundImage: avatarImage,
                      child: avatarImage == null
                          ? Text(
                              profile.name.isNotEmpty ? profile.name[0].toUpperCase() : 'D',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 44,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0058BE),
                              ),
                            )
                          : null,
                    ),
                  ),
                  InkWell(
                    onTap: () => _showAvatarOptionsSheet(profile, isDark),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0058BE),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark ? const Color(0xFF121212) : Colors.white,
                          width: 2.5,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 2. Display Name (Editable)
            if (_isEditingName)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 200,
                    child: TextField(
                      controller: _nameController,
                      autofocus: true,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF191C1D),
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 4),
                        hintText: 'Enter name',
                      ),
                      onSubmitted: (_) => _saveName(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF238636)),
                    onPressed: _saveName,
                  ),
                ],
              )
            else
              GestureDetector(
                onTap: () => setState(() => _isEditingName = true),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      profile.name,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF191C1D),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.edit_rounded,
                      size: 16,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                  ],
                ),
              ),

            // GitHub Handle pill
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF161B22) : const Color(0xFFE8EAED),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? const Color(0xFF30363D) : const Color(0xFFD0D7DE),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.code_rounded,
                    size: 14,
                    color: isDark ? const Color(0xFF58A6FF) : const Color(0xFF0969DA),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '@${profile.githubUsername}',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? const Color(0xFF58A6FF) : const Color(0xFF0969DA),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),
            Text(
              '$open open · $completed done · $dueToday due today',
              style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 12),

            // Progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: rate,
                minHeight: 6,
                backgroundColor: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE8EAED),
                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF0058BE)),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              total == 0 ? 'Add your first task to get started' : '${(rate * 100).round()}% tasks completed',
              style: const TextStyle(fontFamily: 'Inter', fontSize: 11.5, color: Colors.grey),
            ),

            const SizedBox(height: 24),

            // 3. GitHub Profile Connection & Sync Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF161B22) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDark ? const Color(0xFF30363D) : const Color(0xFFD0D7DE),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.05),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF238636).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.terminal_rounded,
                          color: Color(0xFF238636),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'GitHub Connection',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : const Color(0xFF191C1D),
                              ),
                            ),
                            Text(
                              'Fetch and track your profile & repositories',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // GitHub Username Input Field
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0D1117) : const Color(0xFFF6F8FA),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? const Color(0xFF30363D) : const Color(0xFFD0D7DE),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    child: Row(
                      children: [
                        const Icon(Icons.person_outline_rounded, size: 20, color: Colors.grey),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _githubController,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              color: isDark ? Colors.white : const Color(0xFF191C1D),
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Enter GitHub username (e.g. Deepan9884)',
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            onSubmitted: (_) {
                              _saveGitHubUsername();
                              _handleFetchGitHub();
                            },
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.save_rounded, size: 18, color: Color(0xFF0058BE)),
                          tooltip: 'Save Username',
                          onPressed: _saveGitHubUsername,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Fetch Button
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton.icon(
                      onPressed: _isFetchingGitHub ? null : _handleFetchGitHub,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF238636),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _isFetchingGitHub
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.cloud_download_rounded, size: 18),
                      label: Text(
                        _isFetchingGitHub ? 'Fetching from GitHub...' : 'Fetch GitHub Profile & Repos',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),

                  if (profile.bio.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      profile.bio,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12.5,
                        fontStyle: FontStyle.italic,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],

                  ],
              ),
            ),

            const SizedBox(height: 24),

            // Coding Platforms Fetching Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF161B22) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? const Color(0xFF30363D) : const Color(0xFFE1E4E8),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFA116).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.terminal_rounded,
                          color: Color(0xFFFFA116),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Coding Platforms',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : const Color(0xFF191C1D),
                              ),
                            ),
                            Text(
                              'Enter handles to fetch live problem counts & ratings',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11.5,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 1. LEETCODE BAR
                  _buildPlatformFetchBar(
                    platformName: 'LeetCode',
                    brandColor: const Color(0xFFFFA116),
                    brandIcon: Icons.bolt_rounded,
                    controller: _leetCodeController,
                    hintText: 'LeetCode handle (e.g. Deepan9884)',
                    isFetching: _isFetchingLeetCode,
                    onFetch: _handleFetchLeetCode,
                    stats: codingData.leetCode,
                    isDark: isDark,
                  ),

                  const SizedBox(height: 16),

                  // 2. CODECHEF BAR
                  _buildPlatformFetchBar(
                    platformName: 'CodeChef',
                    brandColor: const Color(0xFF9E6539),
                    brandIcon: Icons.restaurant_rounded,
                    controller: _codeChefController,
                    hintText: 'CodeChef handle (e.g. deepan9884)',
                    isFetching: _isFetchingCodeChef,
                    onFetch: _handleFetchCodeChef,
                    stats: codingData.codeChef,
                    isDark: isDark,
                  ),

                  const SizedBox(height: 16),

                  // 3. HACKERRANK BAR
                  _buildPlatformFetchBar(
                    platformName: 'HackerRank',
                    brandColor: const Color(0xFF00EA64),
                    brandIcon: Icons.military_tech_rounded,
                    controller: _hackerRankController,
                    hintText: 'HackerRank handle (e.g. deepan9884)',
                    isFetching: _isFetchingHackerRank,
                    onFetch: _handleFetchHackerRank,
                    stats: codingData.hackerRank,
                    isDark: isDark,
                  ),

                  const SizedBox(height: 18),

                  // Fetch All Button
                  SizedBox(
                    width: double.infinity,
                    height: 42,
                    child: OutlinedButton.icon(
                      onPressed: _isFetchingAllPlatforms ? null : _handleFetchAllCoding,
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color: isDark ? const Color(0xFF58A6FF) : const Color(0xFF0058BE),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: _isFetchingAllPlatforms
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.sync_rounded, size: 18),
                      label: Text(
                        _isFetchingAllPlatforms
                            ? 'Syncing All Platforms...'
                            : 'Sync All Coding Platforms',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // GitHub projects: token + commit sync
            const GithubSyncCard(),

            const SizedBox(height: 30),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildPlatformFetchBar({
    required String platformName,
    required Color brandColor,
    required IconData brandIcon,
    required TextEditingController controller,
    required String hintText,
    required bool isFetching,
    required VoidCallback onFetch,
    required PlatformStats stats,
    required bool isDark,
  }) {
    final hasData = stats.totalSolved > 0 || (stats.rating ?? 0) > 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D1117) : const Color(0xFFF6F8FA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF21262D) : const Color(0xFFE1E4E8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(brandIcon, size: 16, color: brandColor),
              const SizedBox(width: 6),
              Text(
                platformName,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF191C1D),
                ),
              ),
              const Spacer(),
              if (hasData)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: brandColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${stats.totalSolved} Solved',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: brandColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Input field and Fetch Button in a compact bar
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF161B22) : Colors.white,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: isDark ? const Color(0xFF30363D) : const Color(0xFFD0D7DE),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  child: TextField(
                    controller: controller,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      color: isDark ? Colors.white : const Color(0xFF191C1D),
                    ),
                    decoration: InputDecoration(
                      hintText: hintText,
                      hintStyle: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onSubmitted: (_) => onFetch(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 38,
                child: ElevatedButton.icon(
                  onPressed: isFetching ? null : onFetch,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: brandColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  icon: isFetching
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.download_rounded, size: 15),
                  label: Text(
                    isFetching ? 'Fetching' : 'Fetch',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Stats preview pill if fetched
          if (hasData) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF161B22) : Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Text(
                    '${stats.totalSolved} Solved',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: brandColor,
                    ),
                  ),
                  if (stats.hasDifficultySplit) ...[
                    const SizedBox(width: 6),
                    Text(
                      '(E:${stats.easySolved} · M:${stats.mediumSolved} · H:${stats.hardSolved})',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 10.5,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                  if ((stats.rating ?? 0) > 0) ...[
                    const SizedBox(width: 6),
                    Text(
                      '· Rating: ${stats.rating}',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                  if (stats.badgeOrRank.isNotEmpty) ...[
                    const Spacer(),
                    Text(
                      stats.badgeOrRank,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 10.5,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
