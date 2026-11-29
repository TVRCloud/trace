import 'package:flutter/material.dart';

import '../../core/api/backup_api.dart';
import '../../shared/motion.dart';
import '../../theme/tokens.dart';

/// A whole number that counts up to its value once, in the large display style.
class CountFigure extends StatelessWidget {
  const CountFigure(this.value, {super.key, this.size = 40});
  final int value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = displayMoney(context, size: size);
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: Motion.of(context, Motion.slow),
      curve: Motion.settle,
      builder: (_, v, _) => Text('$v', style: style),
    );
  }
}

/// One line per kind of row in a backup that was just made: the name and how many went in. Kinds with nothing
/// in them are left out.
class MadeRows extends StatelessWidget {
  const MadeRows({super.key, required this.counts});
  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        for (final k in backupKinds)
          if ((counts[k.key] ?? 0) > 0)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.xs + 2),
                child: Row(
                  children: [
                    Expanded(child: Text(k.label, style: t.bodyMedium)),
                    Text('${counts[k.key]}', style: t.titleSmall),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

/// One line per kind of row in a restore preview: the name, how many would be added, and how many are already
/// here (kept as they are). Kinds with nothing in the backup are left out.
class RestoreRows extends StatelessWidget {
  const RestoreRows({super.key, required this.counts});
  final Map<String, RestoreCount> counts;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    // Past this much text the name and the counts would fight for one line, so the counts go underneath.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final k in backupKinds)
          if ((counts[k.key]?.inBackup ?? 0) > 0)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.xs + 2),
                child: _row(t, c, k.label, counts[k.key]!, stacked: stacked),
              ),
            ),
      ],
    );
  }

  Widget _row(
    TextTheme t,
    AppColors c,
    String label,
    RestoreCount n, {
    required bool stacked,
  }) {
    final add = Text(
      n.toCreate == 0 ? 'Nothing new' : '${n.toCreate} to add',
      style: t.titleSmall?.copyWith(color: n.toCreate == 0 ? c.ink2 : c.ink),
    );
    final here = n.existing > 0
        ? Text('${n.existing} already here', style: t.bodySmall)
        : null;
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.bodyMedium),
          add,
          ?here,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: t.bodyMedium)),
        const SizedBox(width: AppSpace.m),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [add, ?here],
        ),
      ],
    );
  }
}
