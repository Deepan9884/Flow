import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../models/project.dart';
import '../providers/project_provider.dart';

const projectPalette = <int>[
  0xFF0058BE,
  0xFF7C3AED,
  0xFF16A34A,
  0xFFF59E0B,
  0xFFEF4444,
  0xFFEC4899,
  0xFF0EA5E9,
  0xFF64748B,
];

/// Create ([project] == null) or edit a project.
Future<void> showProjectEditor(BuildContext context, {Project? project}) {
  return showDialog<void>(context: context, builder: (_) => _ProjectEditor(project: project));
}

class _ProjectEditor extends HookConsumerWidget {
  final Project? project;
  const _ProjectEditor({this.project});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = project;
    final name = useTextEditingController(text: p?.name ?? '');
    final desc = useTextEditingController(text: p?.description ?? '');
    final repo = useTextEditingController(text: p?.githubRepo ?? '');
    final color = useState(p?.colorValue ?? projectPalette.first);
    final status = useState(p?.status ?? ProjectStatus.active);
    final deadline = useState<DateTime?>(p?.deadline);
    final error = useState<String?>(null);

    Future<void> save() async {
      final n = name.text.trim();
      if (n.isEmpty) {
        error.value = 'Give the project a name';
        return;
      }
      final r = repo.text.trim();
      if (r.isNotEmpty && !RegExp(r'^[\w.-]+/[\w.-]+$').hasMatch(r)) {
        error.value = 'Repo must look like owner/name';
        return;
      }
      final notifier = ref.read(projectListProvider.notifier);
      if (p == null) {
        await notifier.create(
          name: n,
          description: desc.text.trim().isEmpty ? null : desc.text.trim(),
          colorValue: color.value,
          status: status.value,
          deadline: deadline.value,
          githubRepo: r.isEmpty ? null : r,
        );
      } else {
        await notifier.update(p.copyWith(
          name: n,
          description: desc.text.trim().isEmpty ? null : desc.text.trim(),
          colorValue: color.value,
          status: status.value,
          deadline: deadline.value,
          githubRepo: r.isEmpty ? null : r,
        ));
      }
      if (context.mounted) Navigator.of(context).pop();
    }

    return AlertDialog(
      title: Text(p == null ? 'New project' : 'Edit project'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: name,
                autofocus: p == null,
                decoration: InputDecoration(labelText: 'Name', errorText: error.value),
                onChanged: (_) => error.value = null,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: desc,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Description (optional)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: repo,
                decoration: const InputDecoration(
                  labelText: 'GitHub repo (optional)',
                  hintText: 'owner/name',
                  helperText: 'Commits to this repo are tracked automatically',
                ),
              ),
              const SizedBox(height: 16),
              Text('Colour', style: TextStyle(fontSize: 12.5, color: context.flowMuted)),
              const SizedBox(height: 8),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final c in projectPalette)
                  GestureDetector(
                    onTap: () => color.value = c,
                    child: AnimatedContainer(
                      duration: FlowMotion.fast,
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: color.value == c ? context.flowText : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: color.value == c
                          ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                          : null,
                    ),
                  ),
              ]),
              const SizedBox(height: 16),
              DropdownButtonFormField<ProjectStatus>(
                initialValue: status.value,
                decoration: const InputDecoration(labelText: 'Status'),
                items: [
                  for (final s in ProjectStatus.values)
                    DropdownMenuItem(
                        value: s, child: Text(s.name[0].toUpperCase() + s.name.substring(1))),
                ],
                onChanged: (v) => status.value = v ?? status.value,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: deadline.value ?? now.add(const Duration(days: 14)),
                    firstDate: DateTime(now.year - 1),
                    lastDate: DateTime(now.year + 5),
                  );
                  if (picked != null) deadline.value = picked;
                },
                icon: const Icon(Icons.event_rounded, size: 18),
                label: Text(deadline.value == null
                    ? 'Set a deadline'
                    : 'Deadline ${DateFormat('MMM d, y').format(deadline.value!)}'),
              ),
              if (deadline.value != null)
                TextButton(
                  onPressed: () => deadline.value = null,
                  child: const Text('Clear deadline'),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: save, child: Text(p == null ? 'Create' : 'Save')),
      ],
    );
  }
}
