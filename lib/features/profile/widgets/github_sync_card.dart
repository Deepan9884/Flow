import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../projects/providers/project_provider.dart';
import '../../projects/services/github_service.dart';
import '../../settings/widgets/settings_tiles.dart';
import '../providers/user_profile_provider.dart';

/// GitHub username + optional token + manual sync for commit tracking.
class GithubSyncCard extends HookConsumerWidget {
  const GithubSyncCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    final sync = ref.watch(projectSyncProvider);
    final projects = ref.watch(projectListProvider);
    final user = useTextEditingController(text: profile.githubUsername);
    final token = useTextEditingController();
    final obscure = useState(true);
    final tokenSnap = useFuture(useMemoized(GithubService.loadToken));

    useEffect(() {
      if (tokenSnap.hasData && token.text.isEmpty) token.text = tokenSnap.data ?? '';
      return null;
    }, [tokenSnap.data]);

    final status = <String>[
      '${projects.where((p) => !p.archived).length} projects',
      if (sync.lastRun != null) 'synced ${DateFormat('MMM d, h:mm a').format(sync.lastRun!)}',
      if (sync.rateRemaining != null) '${sync.rateRemaining} API calls left',
    ].join(' · ');

    return SettingsGroup(
      footer: 'Flow reads your commits from GitHub whenever you open the app, and marks them on '
          'each project. A token is optional: it adds private repos and raises the rate limit '
          'from 60 to 5,000 requests per hour. Create one at github.com/settings/tokens with '
          'the "repo" (read) scope.',
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: [
            TextField(
              controller: user,
              decoration: const InputDecoration(
                labelText: 'GitHub username',
                prefixText: '@',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: token,
              obscureText: obscure.value,
              decoration: InputDecoration(
                labelText: 'Personal access token (optional)',
                suffixIcon: IconButton(
                  icon: Icon(obscure.value ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                  onPressed: () => obscure.value = !obscure.value,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: Text(
                  sync.error ?? status,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: sync.error != null ? FlowColors.danger : context.flowMuted,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: sync.syncing
                    ? null
                    : () async {
                        await ref
                            .read(userProfileProvider.notifier)
                            .updateGithubUsername(user.text);
                        await GithubService.saveToken(token.text);
                        await ref.read(projectSyncProvider.notifier).syncAll(force: true);
                      },
                icon: sync.syncing
                    ? const SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.sync_rounded, size: 18),
                label: Text(sync.syncing ? 'Syncing…' : 'Save & sync'),
              ),
            ]),
          ]),
        ),
      ],
    );
  }
}
