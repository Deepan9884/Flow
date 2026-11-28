import 'package:flutter_test/flutter_test.dart';
import 'package:flow_todo/features/categories/models/category.dart';
import 'package:flow_todo/features/projects/models/project.dart';
import 'package:flow_todo/features/tasks/models/completion_event.dart';
import 'package:flow_todo/features/tasks/models/task.dart';
import 'package:flow_todo/services/backup_codec.dart';

final t0 = DateTime(2026, 11, 1, 9);

Task task() => Task(
      uuid: 't1',
      title: 'Ship it',
      categoryIds: const ['c1'],
      subtasks: const [],
      projectId: 'p1',
      isCompleted: true,
      completedAt: t0,
      createdAt: t0,
      updatedAt: t0,
    );

void main() {
  test('v2 round trip keeps tasks, links, projects and history', () {
    final data = BackupData(
      tasks: [task()],
      categories: [const Category(uuid: 'c1', name: 'Work', colorValue: 0xFF0058BE)],
      projects: [
        Project(uuid: 'p1', name: 'Flow', githubRepo: 'me/flow', createdAt: t0, updatedAt: t0)
      ],
      completions: [
        CompletionEvent(
            uuid: 't1@1', taskUuid: 't1', title: 'Ship it', completedAt: t0, categoryIds: const ['c1'])
      ],
    );
    final back = BackupCodec.decode(BackupCodec.encodeString(data, t0));
    expect(back.version, 2);
    expect(back.tasks.single.uuid, 't1'); // uuid preserved, so links survive
    expect(back.tasks.single.categoryIds, ['c1']);
    expect(back.tasks.single.projectId, 'p1');
    expect(back.tasks.single.completedAt, t0);
    expect(back.categories.single.uuid, 'c1');
    expect(back.projects.single.githubRepo, 'me/flow');
    expect(back.completions.single.taskUuid, 't1');
  });

  test('v1 file (no projects/history) still imports', () {
    const v1 = '{"app":"flow_todo","version":1,"exportedAt":"2026-01-01T00:00:00",'
        '"tasks":[{"uuid":"a","title":"Old","categoryIds":[],"subtasks":[],'
        '"createdAt":"2026-01-01T00:00:00","updatedAt":"2026-01-01T00:00:00"}],'
        '"categories":[]}';
    final d = BackupCodec.decode(v1);
    expect(d.version, 1);
    expect(d.tasks.single.title, 'Old');
    expect(d.tasks.single.completedAt, isNull);
    expect(d.projects, isEmpty);
    expect(d.completions, isEmpty);
  });

  test('malformed entries are skipped, not fatal', () {
    const raw = '{"app":"flow_todo","version":2,"tasks":[1,{"nope":true}],"categories":[]}';
    expect(BackupCodec.decode(raw).tasks, isEmpty);
  });

  test('non-Flow files are rejected', () {
    expect(() => BackupCodec.decode('{"hello":1}'), throwsFormatException);
    expect(() => BackupCodec.decode('[]'), throwsFormatException);
  });

  test('merge rule: missing local is taken, newer wins, equal keeps local', () {
    expect(BackupCodec.incomingWins(null, t0), isTrue);
    expect(BackupCodec.incomingWins(t0, t0.add(const Duration(minutes: 1))), isTrue);
    expect(BackupCodec.incomingWins(t0, t0), isFalse);
    expect(BackupCodec.incomingWins(t0, t0.subtract(const Duration(minutes: 1))), isFalse);
  });
}
