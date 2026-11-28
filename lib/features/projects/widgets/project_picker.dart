import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../models/project.dart';
import '../providers/project_provider.dart';

/// Dropdown to link a task to a project (or none). Hidden when the user has
/// no projects, so it never clutters the form for people who don't use them.
class ProjectPickerField extends ConsumerWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  const ProjectPickerField({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectListProvider).where((p) => !p.archived || p.uuid == value).toList();
    if (projects.isEmpty) return const SizedBox.shrink();
    final safeValue = projects.any((p) => p.uuid == value) ? value : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Project', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          initialValue: safeValue,
          isExpanded: true,
          decoration: const InputDecoration(isDense: true),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('No project')),
            for (final Project p in projects)
              DropdownMenuItem<String?>(
                value: p.uuid,
                child: Row(children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: Color(p.colorValue), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: Text(p.name, overflow: TextOverflow.ellipsis)),
                ]),
              ),
          ],
          onChanged: onChanged,
        ),
      ],
    );
  }
}
