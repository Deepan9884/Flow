import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'cloud_controller.dart';

/// Starts cloud sync once the first frame is up, so it can never delay or
/// break app launch.
class CloudBootstrap extends ConsumerStatefulWidget {
  final Widget child;
  const CloudBootstrap({super.key, required this.child});

  @override
  ConsumerState<CloudBootstrap> createState() => _CloudBootstrapState();
}

class _CloudBootstrapState extends ConsumerState<CloudBootstrap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(cloudProvider.notifier).start();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
