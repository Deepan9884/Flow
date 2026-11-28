class GitHubRepoItem {
  final String name;
  final String fullName;
  final String description;
  final String language;
  final int starsCount;
  final int forksCount;
  final int openIssuesCount;
  final bool isPrivate;
  final DateTime updatedAt;
  final String htmlUrl;
  final String defaultBranch;

  const GitHubRepoItem({
    required this.name,
    required this.fullName,
    required this.description,
    required this.language,
    required this.starsCount,
    required this.forksCount,
    required this.openIssuesCount,
    required this.isPrivate,
    required this.updatedAt,
    required this.htmlUrl,
    required this.defaultBranch,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'fullName': fullName,
        'description': description,
        'language': language,
        'starsCount': starsCount,
        'forksCount': forksCount,
        'openIssuesCount': openIssuesCount,
        'isPrivate': isPrivate,
        'updatedAt': updatedAt.toIso8601String(),
        'htmlUrl': htmlUrl,
        'defaultBranch': defaultBranch,
      };

  factory GitHubRepoItem.fromJson(Map<String, dynamic> json) => GitHubRepoItem(
        name: json['name'] as String? ?? '',
        fullName: json['fullName'] as String? ?? '',
        description: json['description'] as String? ?? '',
        language: json['language'] as String? ?? 'Dart',
        starsCount: json['starsCount'] as int? ?? 0,
        forksCount: json['forksCount'] as int? ?? 0,
        openIssuesCount: json['openIssuesCount'] as int? ?? 0,
        isPrivate: json['isPrivate'] as bool? ?? false,
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
        htmlUrl: json['htmlUrl'] as String? ?? '',
        defaultBranch: json['defaultBranch'] as String? ?? 'main',
      );

  factory GitHubRepoItem.fromGitHubApi(Map<String, dynamic> json) => GitHubRepoItem(
        name: json['name'] as String? ?? '',
        fullName: json['full_name'] as String? ?? '',
        description: json['description'] as String? ?? '',
        language: json['language'] as String? ?? 'Code',
        starsCount: json['stargazers_count'] as int? ?? 0,
        forksCount: json['forks_count'] as int? ?? 0,
        openIssuesCount: json['open_issues_count'] as int? ?? 0,
        isPrivate: json['private'] as bool? ?? false,
        updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '') ?? DateTime.now(),
        htmlUrl: json['htmlUrl'] as String? ?? json['html_url'] as String? ?? '',
        defaultBranch: json['default_branch'] as String? ?? 'main',
      );
}

class UserProfile {
  final String name;
  final String githubUsername;
  final String bio;
  final String avatarUrl;
  final String? avatarLocalPath;
  final int publicReposCount;
  final int followersCount;
  final int followingCount;
  final String selectedRepo;
  final List<GitHubRepoItem> repositories;
  final List<String> trackedProjects;
  final DateTime? lastSyncedAt;

  const UserProfile({
    this.name = '',
    this.githubUsername = '',
    this.bio = '',
    this.avatarUrl = '',
    this.avatarLocalPath,
    this.publicReposCount = 0,
    this.followersCount = 0,
    this.followingCount = 0,
    this.selectedRepo = '',
    this.repositories = const [],
    this.trackedProjects = const [],
    this.lastSyncedAt,
  });

  UserProfile copyWith({
    String? name,
    String? githubUsername,
    String? bio,
    String? avatarUrl,
    String? avatarLocalPath,
    int? publicReposCount,
    int? followersCount,
    int? followingCount,
    String? selectedRepo,
    List<GitHubRepoItem>? repositories,
    List<String>? trackedProjects,
    DateTime? lastSyncedAt,
    bool clearAvatarLocalPath = false,
  }) {
    return UserProfile(
      name: name ?? this.name,
      githubUsername: githubUsername ?? this.githubUsername,
      bio: bio ?? this.bio,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      avatarLocalPath: clearAvatarLocalPath ? null : (avatarLocalPath ?? this.avatarLocalPath),
      publicReposCount: publicReposCount ?? this.publicReposCount,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
      selectedRepo: selectedRepo ?? this.selectedRepo,
      repositories: repositories ?? this.repositories,
      trackedProjects: trackedProjects ?? this.trackedProjects,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'githubUsername': githubUsername,
        'bio': bio,
        'avatarUrl': avatarUrl,
        'avatarLocalPath': avatarLocalPath,
        'publicReposCount': publicReposCount,
        'followersCount': followersCount,
        'followingCount': followingCount,
        'selectedRepo': selectedRepo,
        'repositories': repositories.map((r) => r.toJson()).toList(),
        'trackedProjects': trackedProjects,
        'lastSyncedAt': lastSyncedAt?.toIso8601String(),
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        name: json['name'] as String? ?? '',
        githubUsername: json['githubUsername'] as String? ?? '',
        bio: json['bio'] as String? ?? '',
        avatarUrl: json['avatarUrl'] as String? ?? '',
        avatarLocalPath: json['avatarLocalPath'] as String?,
        publicReposCount: json['publicReposCount'] as int? ?? 0,
        followersCount: json['followersCount'] as int? ?? 0,
        followingCount: json['followingCount'] as int? ?? 0,
        selectedRepo: json['selectedRepo'] as String? ?? '',
        repositories: (json['repositories'] as List<dynamic>?)
                ?.map((e) => GitHubRepoItem.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        trackedProjects: (json['trackedProjects'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        lastSyncedAt: DateTime.tryParse(json['lastSyncedAt'] as String? ?? ''),
      );
}
