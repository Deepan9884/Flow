import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:isar/isar.dart';
import '../../../core/db/fast_hash.dart';

part 'focus_session.freezed.dart';
part 'focus_session.g.dart';

/// A focus/work session. A running session has [endedAt] == null so it
/// survives the app being closed.
@Collection(ignore: {'copyWith'})
@freezed
class FocusSession with _$FocusSession {
  const FocusSession._();

  const factory FocusSession({
    required String uuid,
    @Index() String? projectId, // ignore: invalid_annotation_target
    String? taskId,
    @Index() required DateTime startedAt, // ignore: invalid_annotation_target
    DateTime? endedAt,
    int? durationSeconds,
    int? plannedSeconds,
    String? note,
  }) = _FocusSession;

  Id get isarId => fastHash(uuid);

  factory FocusSession.fromJson(Map<String, dynamic> json) => _$FocusSessionFromJson(json);
}
