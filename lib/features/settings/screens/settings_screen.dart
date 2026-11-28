import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../services/alert_settings_service.dart';
import '../../../services/media_import_service.dart';
import '../../../services/notification_service.dart';
import '../../../widgets/flow_layout.dart';
import '../../../widgets/flow_ui.dart';
import '../../ai/models/ai_config.dart';
import '../../ai/providers/ai_chat_provider.dart';
import '../../analytics/analytics_providers.dart';
import '../../analytics/analytics_screen.dart';
import '../../profile/models/user_profile.dart';
import '../../profile/providers/user_profile_provider.dart';
import '../../profile/screens/profile_screen.dart';
import '../../tasks/providers/task_provider.dart';
import '../../tasks/widgets/sound_selection_modal.dart';
import '../../cloud/cloud_settings_form.dart';
import '../widgets/settings_tiles.dart';
import '../../../widgets/flow_toast.dart';
import '../../../widgets/wallpaper_contrast.dart';

enum _Section {
  account('Account', Icons.person_rounded),
  cloud('Cloud sync', Icons.cloud_sync_rounded),
  appearance('Appearance', Icons.palette_rounded),
  notifications('Notifications & alerts', Icons.notifications_active_rounded),
  ai('Flow AI', Icons.auto_awesome_rounded);

  final String label;
  final IconData icon;
  const _Section(this.label, this.icon);
}

bool get _isAndroid => !kIsWeb && Platform.isAndroid;
bool get _hasHaptics => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

void _toast(BuildContext context, String message) {
  flowToast(message);
}

class SettingsScreen extends HookConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = useState(_Section.account);
    final wide = MediaQuery.sizeOf(context).width >= 900;

    if (!wide) {
      return FlowPage(
        title: 'Settings',
        maxWidth: 720,
        children: [
          for (final s in _Section.values) ...[
            FlowSectionLabel(s.label, padding: const EdgeInsets.symmetric(horizontal: 4)),
            ..._sectionBody(context, ref, s),
          ],
        ],
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 240,
              child: WallpaperPanel(
                radius: 12,
                margin: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 20, 10, 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 12, top: 4),
                      child: Text(
                        'Settings',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                          color: context.flowText,
                        ),
                      ),
                    ),
                    for (final s in _Section.values)
                      _NavItem(
                        section: s,
                        selected: s == selected.value,
                        onTap: () => selected.value = s,
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 28, 32, 60),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 16),
                        child: Text(selected.value.label,
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: context.backdropText(context.flowText),
                                shadows: context.backdropShadows)),
                      ),
                      ..._sectionBody(context, ref, selected.value),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _sectionBody(BuildContext context, WidgetRef ref, _Section s) {
    final children = switch (s) {
      _Section.account => _account(context, ref),
      _Section.cloud => [const CloudSettingsForm()],
      _Section.appearance => _appearance(context, ref),
      _Section.notifications => _notifications(context, ref),
      _Section.ai => [const _AiForm()],
    };
    return [for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 16), child: c)];
  }

  // ───────────────────────── Account ─────────────────────────

  List<Widget> _account(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    final snap = ref.watch(taskSnapshotProvider);
    return [
      FlowCard(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
        child: Row(children: [
          _Avatar(profile: profile),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(profile.name.isEmpty ? 'Your profile' : profile.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                profile.githubUsername.isEmpty
                    ? 'Add your GitHub username to track projects'
                    : '@${profile.githubUsername}',
                style: TextStyle(fontSize: 13, color: context.flowMuted),
              ),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: context.flowMuted),
        ]),
      ),
      SettingsGroup(children: [
        SettingsTile(
          icon: Icons.insights_rounded,
          color: const Color(0xFF0EA5E9),
          title: 'Insights & analytics',
          subtitle: '${snap.open} open · ${snap.overdue} overdue · ${snap.dueToday} due today',
          showChevron: true,
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const AnalyticsScreen(showBack: true))),
        ),
      ]),
    ];
  }

  // ───────────────────────── Appearance ─────────────────────────

  List<Widget> _appearance(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final notifier = ref.read(themeProvider.notifier);
    final mode = theme.followSystem ? 'system' : (theme.isDark ? 'dark' : 'light');
    final wp = theme.appWallpaperPath;
    final hasWp = wp != null && wp.isNotEmpty && File(wp).existsSync();

    Future<void> deleteFile(String? path) async {
      if (path == null || path.isEmpty) return;
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }

    return [
      SettingsGroup(children: [
        SettingsSegmentedTile<String>(
          icon: Icons.contrast_rounded,
          color: FlowColors.violet,
          title: 'Theme',
          subtitle: 'System follows your device setting',
          value: mode,
          options: const {'system': 'System', 'light': 'Light', 'dark': 'Dark'},
          onChanged: (v) {
            if (v == 'system') {
              notifier.setFollowSystem(true);
            } else {
              notifier.toggleDarkMode(v == 'dark');
            }
          },
        ),
      ]),
      SettingsGroup(
        footer: 'Shown behind your lists. Pick a darker or softer image for the best contrast.',
        children: [
          SettingsTile(
            icon: Icons.wallpaper_rounded,
            color: FlowColors.brandSoft,
            title: 'App wallpaper',
            subtitle: hasWp ? 'Custom image' : 'Not set',
            onTap: () async {
              final path = await MediaImportService.pickAndSaveImage();
              if (path != null) {
                await deleteFile(wp);
                await notifier.updateAppWallpaper(path);
              }
            },
            trailing: hasWp
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(File(wp), width: 44, height: 44, fit: BoxFit.cover),
                    ),
                    IconButton(
                      tooltip: 'Remove wallpaper',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () async {
                        await notifier.updateAppWallpaper(null);
                        await deleteFile(wp);
                      },
                    ),
                  ])
                : Icon(Icons.add_photo_alternate_outlined, color: context.flowMuted),
          ),
        ],
      ),
    ];
  }

  // ───────────────────────── Notifications ─────────────────────────

  List<Widget> _notifications(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final alert = ref.watch(alertSettingsProvider);
    final alertN = ref.read(alertSettingsProvider.notifier);
    final soundName = alert.defaultSoundPath == null
        ? 'System default'
        : alert.defaultSoundPath!.split(RegExp(r'[\\/]')).last;

    return [
      SettingsGroup(children: [
        SettingsSwitchTile(
          icon: Icons.notifications_rounded,
          color: FlowColors.danger,
          title: 'Task reminders',
          subtitle: 'Alerts before and when a task is due',
          value: theme.notificationsEnabled,
          onChanged: (v) async {
            await ref.read(themeProvider.notifier).toggleNotifications(v);
            if (v) await ref.read(taskListProvider.notifier).reloadTasks(); // reschedule now
            if (context.mounted) _toast(context, v ? 'Reminders on' : 'Reminders off');
          },
        ),
      ]),
      SettingsGroup(title: 'Sound & vibration', children: [
        SettingsSwitchTile(
          icon: alert.soundEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded,
          color: FlowColors.warning,
          title: 'Alert sound',
          value: alert.soundEnabled,
          onChanged: alertN.toggleSound,
        ),
        if (alert.soundEnabled) ...[
          SettingsSliderTile(
            icon: Icons.graphic_eq_rounded,
            color: FlowColors.warning,
            title: 'Volume',
            value: alert.soundVolume,
            min: 0.1,
            max: 1.0,
            divisions: 9,
            label: (v) => '${(v * 100).round()}%',
            onChangeEnd: alertN.setSoundVolume,
          ),
          SettingsTile(
            icon: Icons.music_note_rounded,
            color: FlowColors.warning,
            title: 'Default reminder sound',
            subtitle: soundName,
            showChevron: true,
            onTap: () => showSoundSelectionModal(
              context: context,
              currentSoundPath: alert.defaultSoundPath,
              onSoundSelected: alertN.setDefaultSound,
            ),
          ),
        ],
        if (_hasHaptics)
          SettingsSegmentedTile<VibrationIntensity>(
            icon: Icons.vibration_rounded,
            color: FlowColors.violet,
            title: 'Vibration',
            subtitle: 'Tap a level to feel it',
            value: alert.vibrationIntensity,
            options: const {
              VibrationIntensity.low: 'Gentle',
              VibrationIntensity.medium: 'Normal',
              VibrationIntensity.high: 'Strong',
            },
            onChanged: alertN.setVibrationIntensity,
          ),
      ]),
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: FlowCard(
          padding: EdgeInsets.zero,
          child: ExpansionTile(
            leading: const Icon(Icons.build_circle_outlined),
            title: const Text('Troubleshooting',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            subtitle: Text('Test alerts and check permissions',
                style: TextStyle(fontSize: 12.5, color: context.flowMuted)),
            children: [
              SettingsTile(
                icon: Icons.notification_add_rounded,
                title: 'Send a test notification',
                subtitle: 'Uses your sound and volume settings',
                onTap: () async {
                  await NotificationService.showTestNotification(
                      customSoundPath: alert.defaultSoundPath);
                  if (context.mounted) _toast(context, 'Test notification sent');
                },
              ),
              SettingsTile(
                icon: Icons.timer_rounded,
                title: 'Schedule a 5-second alarm',
                subtitle: 'Checks that scheduled alerts really fire',
                onTap: () async {
                  final res = await NotificationService.scheduleTestReminderInSeconds(5);
                  if (context.mounted) {
                    _toast(context, (res['message'] ?? res['error'] ?? 'Alarm scheduled').toString());
                  }
                },
              ),
              if (_isAndroid) ...[
                SettingsTile(
                  icon: Icons.alarm_on_rounded,
                  title: 'Exact alarms',
                  subtitle: 'Needed for on-time reminders on Android',
                  onTap: () async {
                    final ok = await NotificationService.canScheduleExactAlarms();
                    if (ok) {
                      if (context.mounted) _toast(context, 'Exact alarms are allowed');
                    } else {
                      await NotificationService.requestExactAlarmsPermission();
                    }
                  },
                ),
                SettingsTile(
                  icon: Icons.battery_saver_rounded,
                  title: 'Battery & app settings',
                  subtitle: 'Set battery usage to "Unrestricted"',
                  onTap: () => openAppSettings(),
                ),
              ],
            ],
          ),
        ),
      ),
    ];
  }

}

// ───────────────────────── small widgets ─────────────────────────

class _NavItem extends StatelessWidget {
  final _Section section;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({required this.section, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBg = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFF0F172A).withValues(alpha: 0.06);
    final textColor = selected
        ? (isDark ? Colors.white : const Color(0xFF0F172A))
        : (isDark ? Colors.white70 : const Color(0xFF475569));
    final iconColor = selected
        ? (isDark ? Colors.white : FlowColors.brand)
        : (isDark ? Colors.white54 : const Color(0xFF64748B));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(children: [
            Icon(section.icon, size: 17, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                section.label,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  letterSpacing: -0.1,
                  color: textColor,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final UserProfile profile;
  const _Avatar({required this.profile});

  ImageProvider? get _image {
    final local = profile.avatarLocalPath;
    if (local != null && local.isNotEmpty && File(local).existsSync()) return FileImage(File(local));
    if (profile.avatarUrl.isNotEmpty) return NetworkImage(profile.avatarUrl);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final img = _image;
    return CircleAvatar(
      radius: 26,
      backgroundColor: FlowColors.brand.withValues(alpha: 0.15),
      backgroundImage: img,
      child: img == null
          ? Text(profile.name.isEmpty ? '?' : profile.name[0].toUpperCase(),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: FlowColors.brand))
          : null,
    );
  }
}

/// Inline Flow AI settings (name, Gemini key, model).
class _AiForm extends HookConsumerWidget {
  const _AiForm();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(aiChatProvider).config;
    final profileName = ref.watch(userProfileProvider).name;
    final name = useTextEditingController(text: cfg.userName);
    final key = useTextEditingController(text: cfg.apiKey);
    final model = useState(cfg.model);
    final obscure = useState(true);

    // Pick up the persisted config once it finishes loading.
    useEffect(() {
      name.text = cfg.userName;
      key.text = cfg.apiKey;
      model.value = cfg.model;
      return null;
    }, [cfg.userName, cfg.apiKey, cfg.model]);

    return SettingsGroup(
      footer: key.text.trim().isEmpty
          ? 'No key set: Flow AI uses the free tier limits. Get your own key at aistudio.google.com.'
          : 'Your key is stored only on this device.',
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: [
            TextField(
              controller: name,
              decoration: InputDecoration(
                labelText: 'What should Flow call you?',
                hintText: profileName,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: key,
              obscureText: obscure.value,
              decoration: InputDecoration(
                labelText: 'Gemini API key',
                suffixIcon: IconButton(
                  icon: Icon(obscure.value ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                  onPressed: () => obscure.value = !obscure.value,
                ),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: AiConfig.availableModels.contains(model.value)
                  ? model.value
                  : AiConfig.defaultModel,
              decoration: const InputDecoration(labelText: 'Model'),
              items: [
                for (final m in AiConfig.availableModels) DropdownMenuItem(value: m, child: Text(m)),
              ],
              onChanged: (v) => model.value = v ?? AiConfig.defaultModel,
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () async {
                  final typed = name.text.trim();
                  await ref.read(aiChatProvider.notifier).updateConfig(cfg.copyWith(
                        userName: typed.isEmpty ? profileName : typed,
                        apiKey: key.text.trim(),
                        model: model.value,
                      ));
                  if (context.mounted) _toast(context, 'Flow AI settings saved');
                },
                child: const Text('Save'),
              ),
            ),
          ]),
        ),
      ],
    );
  }
}
