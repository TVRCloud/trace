import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/update.dart';

/// Says "Updated to version x.y.z" once, as a toast, on the first launch of a
/// new build. Draws nothing; place it anywhere under a Scaffold.
class UpdatedToast extends ConsumerStatefulWidget {
  const UpdatedToast({super.key});

  @override
  ConsumerState<UpdatedToast> createState() => _UpdatedToastState();
}

class _UpdatedToastState extends ConsumerState<UpdatedToast> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final version = ref.read(justUpdatedProvider.notifier).take();
      if (version == null) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Updated to version $version.')));
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
