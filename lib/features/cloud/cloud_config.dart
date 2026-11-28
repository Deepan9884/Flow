import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Which Supabase project this device talks to. The key is the project's
/// public anon/publishable key (safe to store on a device; row-level security
/// in the database is what protects the data).
class CloudConfig {
  final String url;
  final String anonKey;
  const CloudConfig({required this.url, required this.anonKey});

  /// The Supabase project this build of Flow talks to. The key is the project's
  /// *publishable* key, which is public by design (row-level security protects
  /// the data), so shipping it in the app is safe. Never put the secret /
  /// service-role key here. Override at build time with
  /// `--dart-define=FLOW_SUPABASE_URL=... --dart-define=FLOW_SUPABASE_KEY=...`.
  static const CloudConfig builtIn = CloudConfig(
    url: String.fromEnvironment('FLOW_SUPABASE_URL', defaultValue: 'https://vlbxusfltauaslrwiyzt.supabase.co'),
    anonKey: String.fromEnvironment(
      'FLOW_SUPABASE_KEY',
      defaultValue: 'sb_publishable_gnZsaqCotTmProDzgcGqDQ_cdFTf1oL',
    ),
  );

  static bool get hasBuiltIn => builtIn.isValid;

  bool get isValid => normalizeUrl(url) != null && anonKey.trim().length > 20;

  /// Returns a clean `https://xxxx.supabase.co` style URL, or null if invalid.
  static String? normalizeUrl(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return null;
    if (!s.contains('://')) s = 'https://$s';
    final uri = Uri.tryParse(s);
    if (uri == null || uri.host.isEmpty) return null;
    final local = uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '10.0.2.2';
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && local)) return null;
    // Users sometimes paste ".../rest/v1" or a trailing slash.
    return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null).toString();
  }

  Map<String, dynamic> toJson() => {'url': url, 'anonKey': anonKey};
  factory CloudConfig.fromJson(Map<String, dynamic> j) =>
      CloudConfig(url: j['url'] as String? ?? '', anonKey: j['anonKey'] as String? ?? '');
}

class CloudConfigStorage {
  static const _fileName = 'flow_cloud_config.json';

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  /// The built-in project wins. A manually entered one is only used by builds
  /// that ship without a built-in project.
  static Future<CloudConfig?> load() async {
    if (CloudConfig.hasBuiltIn) return CloudConfig.builtIn;
    try {
      final f = await _file();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        if (j is Map<String, dynamic>) {
          final c = CloudConfig.fromJson(j);
          if (c.isValid) return c;
        }
      }
    } catch (e) {
      debugPrint('Flow cloud config load failed: $e');
    }
    return null;
  }

  static Future<void> save(CloudConfig c) async {
    final f = await _file();
    await f.writeAsString(jsonEncode(c.toJson()), flush: true);
  }

  static Future<void> clear() async {
    try {
      final f = await _file();
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
