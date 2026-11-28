import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:isar/isar.dart';
import '../../../core/db/fast_hash.dart';

part 'project.freezed.dart';
part 'project.g.dart';

enum ProjectStatus { planning, active, paused, done }

/// A project, usually backed by a GitHub repo ([githubRepo] = "owner/name").
/// Commit activity is stored separately as [CommitEvent]s.
@Collection(ignore: {'copyWith'})
@freezed
class Project with _$Project {
  const Project._();

  const factory Project({
    required String uuid,
    required String name,
    String? description,
    @Default(0xFF0058BE) int colorValue,
    String? iconName,
    @Enumerated(EnumType.name) // ignore: invalid_annotation_target
    @Default(ProjectStatus.active)
    ProjectStatus status,
    DateTime? deadline,
    @Index() String? githubRepo, // ignore: invalid_annotation_target
    String? language,
    String? htmlUrl,
    @Default(0) int stars,
    @Default(0) int openIssues,
    @Default(false) bool archived, // hidden from lists, history kept
    DateTime? lastSyncedAt,
    DateTime? lastSeenAt, // for the "+N new commits" badge
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _Project;

  Id get isarId => fastHash(uuid);

  factory Project.fromJson(Map<String, dynamic> json) => _$ProjectFromJson(json);
}
