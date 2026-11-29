import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/data.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../theme/tokens.dart';

/// Settings > Your data: take transactions out as a CSV, or bring a statement in.
class DataScreen extends ConsumerStatefulWidget {
  const DataScreen({super.key});

  @override
  ConsumerState<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends ConsumerState<DataScreen> {
  @override
  void initState() {
    super.initState();
    // Files an earlier export left in the cache go now.
    Future.microtask(() => ref.read(dataFilesProvider).sweep());
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return DetailScaffold(
      showAlertsBell: false,
      title: 'Your data',
      children: [
        staggered(
          0,
          _Tile(
            icon: LucideIcons.fileDown,
            color: RowColors.green,
            title: 'Export',
            message: 'Get your transactions as a CSV file for a spreadsheet, your accountant or your own records.',
            onTap: () => context.push('/settings/data/export'),
          ),
        ),
        const SizedBox(height: AppSpace.m),
        staggered(
          1,
          _Tile(
            icon: LucideIcons.fileUp,
            color: RowColors.indigo,
            title: 'Import',
            message: 'Bring in a bank statement or a CSV from another app. You see what will be added before anything is saved.',
            onTap: () => context.push('/settings/data/import'),
          ),
        ),
        const SizedBox(height: AppSpace.l),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.lock, size: 16, color: c.ink3),
              const SizedBox(width: AppSpace.s),
              Expanded(
                child: Text(
                  'Files go between this phone and the server you connected. Nothing else sees them, and the app keeps no copy.',
                  style: t.bodySmall?.copyWith(color: c.ink3),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return Slab(
      tint: color,
      onTap: () {
        Haptics.select();
        onTap();
      },
      semanticLabel: '$title. $message',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.16),
            ),
            child: SizedBox(
              width: AppSizes.tile,
              height: AppSizes.tile,
              child: Icon(icon, size: 20, color: color),
            ),
          ),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleMedium),
                const SizedBox(height: AppSpace.xs),
                Text(message, style: t.bodyMedium),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s),
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s),
            child: Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
          ),
        ],
      ),
    );
  }
}
