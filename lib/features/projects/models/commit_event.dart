import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:isar/isar.dart';
import '../../../core/db/fast_hash.dart';

part 'commit_event.freezed.dart';
part 'commit_event.g.dart';

/// One GitHub commit on a tracked project. [uuid] is `'$projectId@$sha'`, so
/// re-syncing upserts instead of duplicating and history is never lost.
@Collection(ignore: {'copyWith'})
@freezed
class CommitEvent with _$CommitEvent {
  const CommitEvent._();

  const factory CommitEvent({
    required String uuid,
    @Index() required String projectId, // ignore: invalid_annotation_target
    required String sha,
    required String message,
    String? author,
    @Index() required DateTime committedAt, // ignore: invalid_annotation_target
    int? additions,
    int? deletions,
  }) = _CommitEvent;

  static String idFor(String projectId, String sha) => '$projectId@$sha';

  Id get isarId => fastHash(uuid);

  factory CommitEvent.fromJson(Map<String, dynamic> json) => _$CommitEventFromJson(json);
}
