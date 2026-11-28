import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path_provider/path_provider.dart';

enum VibrationIntensity {
  low,
  medium,
  high,
}

class AlertSettings {
  final bool soundEnabled;
  final double soundVolume; // 0.1 to 1.0
  final bool vibrationEnabled; // Always true (non-customizable)
  final VibrationIntensity vibrationIntensity;
  final String? defaultSoundPath; // app-wide reminder sound; null = system default

  const AlertSettings({
    this.soundEnabled = true,
    this.soundVolume = 0.8,
    this.vibrationEnabled = true,
    this.vibrationIntensity = VibrationIntensity.medium,
    this.defaultSoundPath,
  });

  AlertSettings copyWith({
    bool? soundEnabled,
    double? soundVolume,
    VibrationIntensity? vibrationIntensity,
    String? defaultSoundPath,
    bool clearDefaultSound = false,
  }) {
    return AlertSettings(
      soundEnabled: soundEnabled ?? this.soundEnabled,
      soundVolume: soundVolume ?? this.soundVolume,
      vibrationEnabled: true,
      vibrationIntensity: vibrationIntensity ?? this.vibrationIntensity,
      defaultSoundPath: clearDefaultSound ? null : (defaultSoundPath ?? this.defaultSoundPath),
    );
  }

  Map<String, dynamic> toJson() => {
        'soundEnabled': soundEnabled,
        'soundVolume': soundVolume,
        'vibrationEnabled': true,
        'vibrationIntensity': vibrationIntensity.name,
        'defaultSoundPath': defaultSoundPath,
      };

  factory AlertSettings.fromJson(Map<String, dynamic> json) {
    VibrationIntensity intensity = VibrationIntensity.medium;
    final intensityStr = json['vibrationIntensity'] as String?;
    if (intensityStr == 'low') intensity = VibrationIntensity.low;
    if (intensityStr == 'high') intensity = VibrationIntensity.high;

    return AlertSettings(
      soundEnabled: json['soundEnabled'] as bool? ?? true,
      soundVolume:
          (json['soundVolume'] as num?)?.toDouble().clamp(0.1, 1.0) ?? 0.8,
      vibrationEnabled: true,
      vibrationIntensity: intensity,
      defaultSoundPath: (json['defaultSoundPath'] as String?)?.isEmpty == true
          ? null
          : json['defaultSoundPath'] as String?,
    );
  }

  Int64List get vibrationPattern {
    switch (vibrationIntensity) {
      case VibrationIntensity.low:
        // Gentle: light brief pulses
        return Int64List.fromList([0, 120, 140, 120]);
      case VibrationIntensity.medium:
        // Medium: standard balanced alert pulse
        return Int64List.fromList([0, 300, 200, 300]);
      case VibrationIntensity.high:
        // Strong: powerful multi-burst vibration
        return Int64List.fromList([0, 500, 150, 500, 150, 500]);
    }
  }

  String get vibrationLabel {
    switch (vibrationIntensity) {
      case VibrationIntensity.low:
        return 'Gentle';
      case VibrationIntensity.medium:
        return 'Normal';
      case VibrationIntensity.high:
        return 'Strong';
    }
  }
}

class AlertSettingsService {
  static AlertSettings _current = const AlertSettings();
  static bool _initialized = false;

  static AlertSettings get current => _current;

  static Future<File> _getFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/flow_alert_settings.json');
  }

  static Future<void> init() async {
    if (_initialized) return;
    try {
      final file = await _getFile();
      if (await file.exists()) {
        final content = await file.readAsString();
        final json = jsonDecode(content) as Map<String, dynamic>;
        _current = AlertSettings.fromJson(json);
      }
      _initialized = true;
    } catch (e) {
      debugPrint('AlertSettingsService init error: $e');
    }
  }

  static Future<void> save(AlertSettings settings) async {
    _current = settings;
    try {
      final file = await _getFile();
      await file.writeAsString(jsonEncode(settings.toJson()));
    } catch (e) {
      debugPrint('AlertSettingsService save error: $e');
    }
  }

  /// Triggers a physical haptic pulse matching the intensity level
  static Future<void> triggerHaptic(VibrationIntensity intensity) async {
    try {
      switch (intensity) {
        case VibrationIntensity.low:
          await HapticFeedback.lightImpact();
          break;
        case VibrationIntensity.medium:
          await HapticFeedback.mediumImpact();
          break;
        case VibrationIntensity.high:
          await HapticFeedback.heavyImpact();
          await Future.delayed(const Duration(milliseconds: 90));
          await HapticFeedback.vibrate();
          break;
      }
    } catch (_) {}
  }
}

class AlertSettingsNotifier extends StateNotifier<AlertSettings> {
  AlertSettingsNotifier() : super(AlertSettingsService.current) {
    _init();
  }

  Future<void> _init() async {
    await AlertSettingsService.init();
    state = AlertSettingsService.current;
  }

  Future<void> toggleSound(bool enabled) async {
    final updated = state.copyWith(soundEnabled: enabled);
    state = updated;
    await AlertSettingsService.save(updated);
  }

  Future<void> setSoundVolume(double volume) async {
    final updated = state.copyWith(soundVolume: volume.clamp(0.1, 1.0));
    state = updated;
    await AlertSettingsService.save(updated);
  }

  Future<void> setDefaultSound(String? path) async {
    final updated = (path == null || path.isEmpty)
        ? state.copyWith(clearDefaultSound: true)
        : state.copyWith(defaultSoundPath: path);
    state = updated;
    await AlertSettingsService.save(updated);
  }

  Future<void> setVibrationIntensity(VibrationIntensity intensity) async {
    final updated = state.copyWith(vibrationIntensity: intensity);
    state = updated;
    await AlertSettingsService.save(updated);
    await AlertSettingsService.triggerHaptic(intensity);
  }
}

final alertSettingsProvider =
    StateNotifierProvider<AlertSettingsNotifier, AlertSettings>((ref) {
  return AlertSettingsNotifier();
});
