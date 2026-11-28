import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../../profile/models/user_profile.dart';
import '../models/commit_event.dart';

/// Outcome of a GitHub API call, including rate-limit info.
class GithubResponse<T> {
  final T? data;
  final String? error;
  final int? rateRemaining;
  final DateTime? rateResetsAt;
  const GithubResponse({this.data, this.error, this.rateRemaining, this.rateResetsAt});
  bool get ok => error == null && data != null;
}

/// Parses one item of `GET /repos/{o}/{r}/commits`. Returns null if malformed.
CommitEvent? parseCommit(String projectId, Map<String, dynamic> json) {
  final sha = json['sha'] as String?;
  final commit = json['commit'];
  if (sha == null || commit is! Map<String, dynamic>) return null;
  final author = commit['author'] is Map<String, dynamic>
      ? commit['author'] as Map<String, dynamic>
      : const <String, dynamic>{};
  final dateStr = (author['date'] ?? (commit['committer'] is Map ? (commit['committer'] as Map)['date'] : null)) as String?;
  final date = DateTime.tryParse(dateStr ?? '');
  if (date == null) return null;
  final fullMessage = (commit['message'] as String? ?? '').trim();
  final login = json['author'] is Map ? (json['author'] as Map)['login'] as String? : null;
  return CommitEvent(
    uuid: CommitEvent.idFor(projectId, sha),
    projectId: projectId,
    sha: sha,
    message: fullMessage.split('\n').first,
    author: login ?? author['name'] as String?,
    committedAt: date.toLocal(),
  );
}

class GithubService {
  static const _ua = 'Flow-App/1.0';
  static String? _token;
  static bool _loaded = false;

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/flow_github.json');
  }

  static Future<String?> loadToken() async {
    if (_loaded) return _token;
    _loaded = true;
    try {
      final f = await _file();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        final t = (j is Map ? j['token'] : null) as String?;
        _token = (t == null || t.trim().isEmpty) ? null : t.trim();
      }
    } catch (e) {
      debugPrint('GithubService token load failed: $e');
    }
    return _token;
  }

  static Future<void> saveToken(String? token) async {
    final clean = token?.trim();
    _token = (clean == null || clean.isEmpty) ? null : clean;
    _loaded = true;
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode({'token': _token ?? ''}));
    } catch (e) {
      debugPrint('GithubService token save failed: $e');
    }
  }

  static bool get hasToken => _token != null;

  /// GET [path] (relative to api.github.com), following `per_page` paging for
  /// list endpoints up to [maxPages].
  static Future<GithubResponse<List<dynamic>>> _getList(String path, {int maxPages = 5}) async {
    await loadToken();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    final out = <dynamic>[];
    int? remaining;
    DateTime? resets;
    try {
      for (var page = 1; page <= maxPages; page++) {
        final sep = path.contains('?') ? '&' : '?';
        final req = await client.getUrl(Uri.parse('https://api.github.com$path${sep}per_page=100&page=$page'));
        req.headers.set('User-Agent', _ua);
        req.headers.set('Accept', 'application/vnd.github+json');
        if (_token != null) req.headers.set('Authorization', 'Bearer $_token');
        final res = await req.close();
        remaining = int.tryParse(res.headers.value('x-ratelimit-remaining') ?? '') ?? remaining;
        final resetSecs = int.tryParse(res.headers.value('x-ratelimit-reset') ?? '');
        if (resetSecs != null) resets = DateTime.fromMillisecondsSinceEpoch(resetSecs * 1000);
        final body = await res.transform(utf8.decoder).join();
        if (res.statusCode == 403 || res.statusCode == 429) {
          return GithubResponse(
            error: remaining == 0
                ? 'GitHub rate limit reached. Add a token in Settings for a higher limit.'
                : 'GitHub refused the request (HTTP ${res.statusCode}).',
            rateRemaining: remaining,
            rateResetsAt: resets,
          );
        }
        if (res.statusCode == 404) {
          return GithubResponse(error: 'Not found on GitHub (private repo or wrong name).', rateRemaining: remaining, rateResetsAt: resets);
        }
        if (res.statusCode == 409) {
          // Empty repository: no commits yet.
          return GithubResponse(data: out, rateRemaining: remaining, rateResetsAt: resets);
        }
        if (res.statusCode != 200) {
          return GithubResponse(error: 'GitHub error (HTTP ${res.statusCode}).', rateRemaining: remaining, rateResetsAt: resets);
        }
        final decoded = jsonDecode(body);
        if (decoded is! List) break;
        out.addAll(decoded);
        if (decoded.length < 100) break;
      }
      return GithubResponse(data: out, rateRemaining: remaining, rateResetsAt: resets);
    } on SocketException {
      return const GithubResponse(error: 'No internet connection.');
    } catch (e) {
      return GithubResponse(error: 'GitHub sync failed: $e');
    } finally {
      client.close(force: true);
    }
  }

  /// All repos the user owns. With a token this includes private repos.
  static Future<GithubResponse<List<GitHubRepoItem>>> fetchRepos(String username) async {
    await loadToken();
    final path = _token != null
        ? '/user/repos?affiliation=owner&sort=updated'
        : '/users/${Uri.encodeComponent(username)}/repos?sort=updated&type=owner';
    final res = await _getList(path, maxPages: 5);
    if (!res.ok) {
      return GithubResponse(error: res.error, rateRemaining: res.rateRemaining, rateResetsAt: res.rateResetsAt);
    }
    final repos = <GitHubRepoItem>[
      for (final j in res.data!)
        if (j is Map<String, dynamic>) GitHubRepoItem.fromGitHubApi(j),
    ];
    return GithubResponse(data: repos, rateRemaining: res.rateRemaining, rateResetsAt: res.rateResetsAt);
  }

  /// The user's commits on [fullName] since [since], newest first.
  static Future<GithubResponse<List<CommitEvent>>> fetchCommits({
    required String projectId,
    required String fullName,
    required String author,
    DateTime? since,
  }) async {
    final q = StringBuffer('/repos/$fullName/commits?author=${Uri.encodeComponent(author)}');
    if (since != null) q.write('&since=${since.toUtc().toIso8601String()}');
    final res = await _getList(q.toString(), maxPages: 5);
    if (!res.ok) {
      return GithubResponse(error: res.error, rateRemaining: res.rateRemaining, rateResetsAt: res.rateResetsAt);
    }
    final events = <CommitEvent>[];
    for (final j in res.data!) {
      if (j is Map<String, dynamic>) {
        final e = parseCommit(projectId, j);
        if (e != null) events.add(e);
      }
    }
    return GithubResponse(data: events, rateRemaining: res.rateRemaining, rateResetsAt: res.rateResetsAt);
  }
}
