import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../models/coding_stats.dart';

class CodingStorageService {
  static const _fileName = 'flow_coding_stats.json';
  static CodingProfileData? _cachedData;
  static Future<void> _saveChain = Future.value();

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  static Future<CodingProfileData> loadData() async {
    if (_cachedData != null) return _cachedData!;
    File? file;
    try {
      file = await _file();
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map<String, dynamic>) {
          _cachedData = CodingProfileData.fromJson(json);
          return _cachedData!;
        }
        throw const FormatException('Coding stats file is not a JSON object');
      }
    } catch (e) {
      debugPrint('Error loading coding stats: $e');
      // Keep the unreadable file so the next save cannot destroy it.
      try {
        if (file != null && await file.exists()) {
          await file.copy('${file.path}.bak');
        }
      } catch (_) {}
    }
    _cachedData = const CodingProfileData();
    return _cachedData!;
  }

  /// Saves are chained so overlapping fetches can never interleave writes,
  /// and always persist the newest state. Writes go to a temp file first.
  static Future<void> saveData(CodingProfileData data) {
    _cachedData = data;
    _saveChain = _saveChain.then((_) async {
      try {
        final file = await _file();
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(jsonEncode(_cachedData!.toJson()), flush: true);
        await tmp.rename(file.path);
      } catch (e) {
        debugPrint('Error saving coding stats: $e');
      }
    });
    return _saveChain;
  }
}
