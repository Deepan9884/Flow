import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:isar/isar.dart';
import '../../../core/db/fast_hash.dart';

part 'completion_event.freezed.dart';
part 'completion_event.g.dart';

/// Append-only record of a task completion. Survives recurring rollover and
/// task deletion, so analytics history is never lost. [uuid] is
/// `'$taskUuid@${completedAt.microsecondsSinceEpoch}'`.
@Collection(ignore: {'copyWith'})
@freezed
class CompletionEvent with _$CompletionEvent {
  const CompletionEvent._();

  const factory CompletionEvent({
    required String uuid,
    @Index() required String taskUuid, // ignore: invalid_annotation_target
    required String title,
    @Index() required DateTime completedAt, // ignore: invalid_annotation_target
    DateTime? dueDate,
    @Default(0) int priority,
    required List<String> categoryIds,
    String? projectId,
    @Default(false) bool wasRecurring,
    @Default(false) bool backfilled,
  }) = _CompletionEvent;

  static String idFor(String taskUuid, DateTime completedAt) =>
      '$taskUuid@${completedAt.microsecondsSinceEpoch}';

  Id get isarId => fastHash(uuid);

  factory CompletionEvent.fromJson(Map<String, dynamic> json) =>
      _$CompletionEventFromJson(json);
}
