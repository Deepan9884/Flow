import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/flow_ui.dart';
import '../settings/widgets/settings_tiles.dart';
import 'cloud_config.dart';
import 'cloud_controller.dart';
import 'sync/sync_engine.dart';

/// Short human text + colour for a sync status.
({String label, Color color, IconData icon}) describeSync(CloudState s) {
  if (!s.configured) {
    return (label: 'Not set up', color: FlowColors.warning, icon: Icons.cloud_off_rounded);
  }
  if (!s.signedIn) {
    return (label: 'Signed out', color: FlowColors.warning, icon: Icons.cloud_off_rounded);
  }
  final st = s.sync;
  switch (st.phase) {
    case SyncPhase.syncing:
      return (label: 'Syncing…', color: FlowColors.brand, icon: Icons.sync_rounded);
    case SyncPhase.offline:
      return (label: 'Offline, will retry', color: FlowColors.warning, icon: Icons.cloud_off_rounded);
    case SyncPhase.error:
      return (label: 'Sync problem', color: FlowColors.danger, icon: Icons.error_outline_rounded);
    case SyncPhase.attention:
      return (label: 'Needs your attention', color: FlowColors.danger, icon: Icons.report_problem_rounded);
    case SyncPhase.signedOut:
      return (label: 'Signed out', color: FlowColors.warning, icon: Icons.cloud_off_rounded);
    case SyncPhase.idle:
      final t = st.lastSync;
      return (
        label: t == null ? 'Up to date' : 'Synced ${DateFormat('h:mm a').format(t)}',
        color: FlowColors.success,
        icon: Icons.cloud_done_rounded,
      );
  }
}

class CloudSettingsForm extends HookConsumerWidget {
  const CloudSettingsForm({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloud = ref.watch(cloudProvider);
    final ctl = ref.read(cloudProvider.notifier);
    final info = describeSync(cloud);

    final url = useTextEditingController(text: cloud.config?.url ?? '');
    final key = useTextEditingController(text: cloud.config?.anonKey ?? '');
    final email = useTextEditingController();
    final password = useTextEditingController();
    final hidden = useState(true);
    final editingProject = useState(false);

    // With a built-in project there is nothing to enter: just sign in.
    final builtIn = CloudConfig.hasBuiltIn;
    final showSetup = !builtIn && (!cloud.configured || editingProject.value);

    Widget message() {
      final m = cloud.message;
      if (m == null) return const SizedBox.shrink();
      final color = cloud.messageIsError ? FlowColors.danger : FlowColors.success;
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(cloud.messageIsError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
              size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(m, style: TextStyle(fontSize: 12.5, height: 1.35, color: color))),
        ]),
      );
    }

    const busyIcon = SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsGroup(
          footer: 'Keep your tasks, projects, history, settings and images in sync between your phone '
              'and desktop. Flow always works offline and syncs when it can.',
          children: [
            SettingsTile(
              icon: info.icon,
              color: info.color,
              title: 'Cloud sync',
              subtitle: cloud.signedIn ? cloud.email : info.label,
              trailing: cloud.signedIn
                  ? Text(info.label, style: TextStyle(fontSize: 12.5, color: info.color, fontWeight: FontWeight.w600))
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ── Needs attention (mass-delete guard) ────────────────────────────
        if (cloud.signedIn && cloud.sync.phase == SyncPhase.attention) ...[
          FlowCard(
            color: FlowColors.danger.withValues(alpha: 0.08),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.report_problem_rounded, color: FlowColors.danger, size: 20),
                const SizedBox(width: 8),
                Text('Sync paused', style: Theme.of(context).textTheme.titleMedium),
              ]),
              const SizedBox(height: 8),
              Text(
                cloud.sync.message ?? '',
                style: TextStyle(fontSize: 13, height: 1.4, color: context.flowMuted),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 8, children: [
                FilledButton(
                  onPressed: ctl.restoreMissingFromCloud,
                  child: const Text('Restore from cloud'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: FlowColors.danger),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Delete them everywhere?'),
                        content: Text(
                            '${cloud.sync.blockedDeletions ?? 'These'} items will also be removed from the cloud and your other devices.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                        ],
                      ),
                    );
                    if (ok == true) await ctl.confirmMassDelete();
                  },
                  child: const Text('Delete everywhere'),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
        ],

        // ── 1. Connect a Supabase project ──────────────────────────────────
        if (showSetup)
          SettingsGroup(
            title: 'Your Supabase project',
            footer: 'Create a free project at supabase.com, open SQL Editor and run supabase/schema.sql '
                'from the Flow repo, then copy the Project URL and the anon public key from '
                'Project Settings -> API. Enter the same two values on every device.',
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  TextField(
                    controller: url,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Project URL', hintText: 'https://xxxx.supabase.co'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: key,
                    autocorrect: false,
                    obscureText: hidden.value,
                    decoration: InputDecoration(
                      labelText: 'Anon / publishable key',
                      suffixIcon: IconButton(
                        icon: Icon(hidden.value ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                        onPressed: () => hidden.value = !hidden.value,
                      ),
                    ),
                  ),
                  message(),
                  const SizedBox(height: 14),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (editingProject.value)
                      TextButton(onPressed: () => editingProject.value = false, child: const Text('Cancel')),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: cloud.busy
                          ? null
                          : () async {
                              await ctl.saveConfig(url.text, key.text);
                              if (ref.read(cloudProvider).configured && !ref.read(cloudProvider).messageIsError) {
                                editingProject.value = false;
                              }
                            },
                      icon: cloud.busy ? busyIcon : const Icon(Icons.link_rounded, size: 18),
                      label: const Text('Connect'),
                    ),
                  ]),
                ]),
              ),
            ],
          ),

        // ── 2. Sign in / create account ────────────────────────────────────
        if (!showSetup && !cloud.signedIn)
          SettingsGroup(
            title: 'Account',
            footer: 'Use the same email and password on your phone and desktop. '
                'Your data stays on this device when you sign out.',
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: password,
                    obscureText: hidden.value,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => cloud.busy ? null : ctl.signIn(email.text, password.text),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      suffixIcon: IconButton(
                        icon: Icon(hidden.value ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                        onPressed: () => hidden.value = !hidden.value,
                      ),
                    ),
                  ),
                  message(),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: cloud.busy ? null : () => ctl.signUp(email.text, password.text),
                        child: const Text('Create account'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: cloud.busy ? null : () => ctl.signIn(email.text, password.text),
                        icon: cloud.busy ? busyIcon : const Icon(Icons.login_rounded, size: 18),
                        label: const Text('Sign in'),
                      ),
                    ),
                  ]),
                ]),
              ),
              if (!builtIn)
                SettingsTile(
                  icon: Icons.settings_ethernet_rounded,
                  color: FlowColors.violet,
                  title: 'Change Supabase project',
                  showChevron: true,
                  onTap: () => editingProject.value = true,
                ),
            ],
          ),

        // ── 3. Signed in ───────────────────────────────────────────────────
        if (!showSetup && cloud.signedIn)
          SettingsGroup(
            title: 'This device',
            footer: 'Your Gemini key and GitHub token are never uploaded. Alert sounds and notification '
                'switches stay per device. Enter your keys on each device.',
            children: [
              SettingsTile(
                icon: Icons.sync_rounded,
                color: FlowColors.brand,
                title: 'Sync now',
                subtitle: cloud.sync.message ?? info.label,
                showChevron: true,
                onTap: cloud.sync.phase == SyncPhase.syncing ? null : ctl.syncNow,
                trailing: cloud.sync.phase == SyncPhase.syncing ? busyIcon : null,
              ),
              SettingsTile(
                icon: Icons.logout_rounded,
                color: FlowColors.warning,
                title: 'Sign out',
                subtitle: 'Keeps the data on this device',
                showChevron: true,
                onTap: ctl.signOut,
              ),
              if (!builtIn)
                SettingsTile(
                  icon: Icons.link_off_rounded,
                  color: FlowColors.danger,
                  title: 'Disconnect project',
                  subtitle: 'Forget the project URL and key on this device',
                  showChevron: true,
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Disconnect from the cloud?'),
                        content: const Text(
                            'This device stops syncing. Nothing is deleted here or in the cloud.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Disconnect')),
                        ],
                      ),
                    );
                    if (ok == true) await ctl.removeConfig();
                  },
                ),
            ],
          ),
      ],
    );
  }
}
