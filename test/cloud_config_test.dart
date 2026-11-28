import 'package:flutter_test/flutter_test.dart';
import 'package:flow_todo/features/cloud/cloud_config.dart';
import 'package:flow_todo/features/cloud/sync/sync_state.dart';

void main() {
  group('CloudConfig.normalizeUrl', () {
    test('accepts a normal project URL and strips paths and slashes', () {
      expect(CloudConfig.normalizeUrl('https://abcd.supabase.co'), 'https://abcd.supabase.co');
      expect(CloudConfig.normalizeUrl('https://abcd.supabase.co/'), 'https://abcd.supabase.co');
      expect(CloudConfig.normalizeUrl('  https://abcd.supabase.co/rest/v1  '), 'https://abcd.supabase.co');
    });

    test('adds https when the scheme is missing', () {
      expect(CloudConfig.normalizeUrl('abcd.supabase.co'), 'https://abcd.supabase.co');
    });

    test('rejects empty, garbage and plain http to a remote host', () {
      expect(CloudConfig.normalizeUrl(''), isNull);
      expect(CloudConfig.normalizeUrl('   '), isNull);
      expect(CloudConfig.normalizeUrl('http://abcd.supabase.co'), isNull);
      expect(CloudConfig.normalizeUrl('ftp://abcd.supabase.co'), isNull);
    });

    test('allows http only for local development hosts', () {
      expect(CloudConfig.normalizeUrl('http://localhost:54321'), 'http://localhost:54321');
      expect(CloudConfig.normalizeUrl('http://10.0.2.2:54321'), 'http://10.0.2.2:54321');
    });
  });

  test('a config needs both a valid URL and a plausible key', () {
    const key = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.payload.signature';
    expect(const CloudConfig(url: 'https://a.supabase.co', anonKey: key).isValid, isTrue);
    expect(const CloudConfig(url: 'https://a.supabase.co', anonKey: 'short').isValid, isFalse);
    expect(const CloudConfig(url: '', anonKey: key).isValid, isFalse);
  });

  group('SyncState', () {
    test('survives a JSON round trip including pending media', () {
      final s = SyncState(userId: 'u1', cursor: '2026-01-01T00:00:00.000Z');
      s.entries['task|a'] = const EntryState(123, 456);
      s.entries['task|b'] = const EntryState(7, 8, pending: {'wallpaperPath': 'ref-x.jpg'});

      final back = SyncState.fromJson(s.toJson());
      expect(back.userId, 'u1');
      expect(back.cursor, '2026-01-01T00:00:00.000Z');
      expect(back.entries['task|a']!.hash, 123);
      expect(back.entries['task|b']!.pending, {'wallpaperPath': 'ref-x.jpg'});
    });

    test('ids with separators inside are kept intact', () {
      final s = SyncState();
      s.entries['completion|abc@123|x'] = const EntryState(1, 1);
      expect(s.idsOf('completion').toList(), ['abc@123|x']);
    });

    test('reset forgets everything for a new account', () {
      final s = SyncState(userId: 'u1', cursor: 'c');
      s.entries['task|a'] = const EntryState(1, 1);
      s.reset('u2');
      expect(s.userId, 'u2');
      expect(s.cursor, isNull);
      expect(s.entries, isEmpty);
    });

    test('a corrupt entry is skipped instead of crashing', () {
      final s = SyncState.fromJson({
        'userId': 'u',
        'entries': {'task|ok': {'h': 1, 't': 2}, 'task|bad': {'h': 'x'}},
      });
      expect(s.entries.keys, ['task|ok']);
    });
  });
}
