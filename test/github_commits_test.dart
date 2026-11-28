import 'package:flutter_test/flutter_test.dart';
import 'package:flow_todo/features/projects/models/commit_event.dart';
import 'package:flow_todo/features/projects/providers/project_provider.dart';
import 'package:flow_todo/features/projects/services/github_service.dart';

void main() {
  final sample = {
    'sha': 'abc123',
    'commit': {
      'message': 'Fix login bug\n\nLonger body text',
      'author': {'name': 'Dee', 'date': '2026-11-01T09:30:00Z'},
    },
    'author': {'login': 'dee-dev'},
  };

  test('parseCommit extracts first line, login and a stable id', () {
    final c = parseCommit('p1', sample)!;
    expect(c.sha, 'abc123');
    expect(c.message, 'Fix login bug');
    expect(c.author, 'dee-dev');
    expect(c.uuid, 'p1@abc123');
    expect(c.committedAt.toUtc(), DateTime.utc(2026, 11, 1, 9, 30));
  });

  test('parseCommit rejects malformed items', () {
    expect(parseCommit('p1', {'sha': 'x'}), isNull);
    expect(parseCommit('p1', {'sha': 'x', 'commit': {'author': {}}}), isNull);
  });

  test('same sha re-synced keeps the same id (idempotent upsert)', () {
    expect(parseCommit('p1', sample)!.uuid, parseCommit('p1', sample)!.uuid);
    expect(parseCommit('p2', sample)!.uuid, isNot(parseCommit('p1', sample)!.uuid));
  });

  test('commitsByDay groups by local calendar day', () {
    CommitEvent ev(String sha, DateTime at) => CommitEvent(
        uuid: 'p@$sha', projectId: 'p', sha: sha, message: 'm', committedAt: at);
    final map = commitsByDay([
      ev('a', DateTime(2026, 11, 1, 8)),
      ev('b', DateTime(2026, 11, 1, 23)),
      ev('c', DateTime(2026, 11, 2, 1)),
    ]);
    expect(map[DateTime(2026, 11, 1)], 2);
    expect(map[DateTime(2026, 11, 2)], 1);
  });
}
