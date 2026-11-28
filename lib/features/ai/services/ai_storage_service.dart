import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../models/ai_config.dart';
import '../models/chat_session.dart';

class AiStorageService {
  static const _configFile = 'flow_ai_config.json';
  static const _sessionsFile = 'flow_ai_sessions.json';

  static Future<AiConfig> loadConfig() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_configFile');
      if (await file.exists()) {
        final content = await file.readAsString();
        final json = jsonDecode(content) as Map<String, dynamic>;
        return AiConfig.fromJson(json);
      }
    } catch (e) {
      debugPrint('Error loading AI config: $e');
    }
    return const AiConfig();
  }

  static Future<void> saveConfig(AiConfig config) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_configFile');
      await file.writeAsString(jsonEncode(config.toJson()));
    } catch (e) {
      debugPrint('Error saving AI config: $e');
    }
  }

  static Future<List<ChatSession>> loadSessions() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_sessionsFile');
      if (await file.exists()) {
        final content = await file.readAsString();
        final list = jsonDecode(content) as List<dynamic>;
        return list
            .map((item) => ChatSession.fromJson(item as Map<String, dynamic>))
            .toList();
      }
    } catch (e) {
      debugPrint('Error loading AI sessions: $e');
    }
    return [];
  }

  static Future<void> saveSessions(List<ChatSession> sessions) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$_sessionsFile');
      final jsonList = sessions.map((s) => s.toJson()).toList();
      await file.writeAsString(jsonEncode(jsonList));
    } catch (e) {
      debugPrint('Error saving AI sessions: $e');
    }
  }
}
