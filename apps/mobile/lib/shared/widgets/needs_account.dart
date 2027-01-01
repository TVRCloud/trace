import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// Why a sheet can't save yet (no account, or a transfer with only one) and the way to fix it without leaving: the
/// sheet passes [onAdd], which opens the account sheet over it, so nothing typed is lost.
class NeedsAccount extends StatelessWidget {
  const NeedsAccount({super.key, required this.message, required this.onAdd, this.alignment = WrapAlignment.center});
  final String message;

  /// Null while a save is running.
  final VoidCallback? onAdd;
  final WrapAlignment alignment;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: alignment,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpace.s,
    children: [
      Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      TextButton(
        key: const Key('addAccountFirst'),
        onPressed: onAdd,
        style: TextButton.styleFrom(minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget)),
        child: const Text('Add an account'),
      ),
    ],
  );
}
