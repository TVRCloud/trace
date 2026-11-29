import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/backup_api.dart';
import '../../core/backup.dart';
import '../../core/secure_window.dart';
import '../../shared/haptics.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'backup_sheet.dart';
import 'restore_sheet.dart';

/// Settings > Backup and restore: one calm screen with two actions. Back up now makes an encrypted file you keep
/// anywhere; Restore reads one back in, adding what is missing and never deleting anything.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  String? _fileError;
  bool _picking = false;
  bool _restored = false;
  late final SecureWindow _secure;

  @override
  void initState() {
    super.initState();
    // While this screen is open (a passphrase can be on show) the window stays out of screenshots, screen
    // recordings and the recent apps picture. Held in a field: `ref` cannot be read in dispose.
    _secure = ref.read(secureWindowProvider);
    _secure.set(true);
  }

  @override
  void dispose() {
    _secure.set(false);
    super.dispose();
  }

  Future<void> _backup() async {
    Haptics.select();
    await showBackupSheet(context);
  }

  Future<void> _restore() async {
    if (_picking) return;
    Haptics.select();
    setState(() {
      _picking = true;
      _fileError = null;
      _restored = false;
    });
    BackupFile? file;
    try {
      file = await ref.read(backupFilesProvider).pick();
    } on BackupFileProblem catch (e) {
      if (mounted) setState(() => _fileError = e.message);
    } catch (_) {
      if (mounted) setState(() => _fileError = "Couldn't open that file.");
    }
    if (!mounted) return;
    setState(() => _picking = false);
    if (file == null) return;
    final done = await showRestoreSheet(context, file);
    if (mounted && done == true) setState(() => _restored = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return DetailScaffold(
      showAlertsBell: false,
      title: 'Backup and restore',
      children: [
        Text(
          'Keep a private copy of your data. If you change phones or move servers, you can bring it back.',
          style: t.bodyMedium,
        ),
        const SizedBox(height: AppSpace.l),
        staggered(
          0,
          Slab(
            tint: RowColors.indigo,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _Disc(icon: LucideIcons.lock, color: RowColors.indigo),
                    const SizedBox(width: AppSpace.m),
                    Expanded(child: Text('Keep a copy', style: t.titleMedium)),
                  ],
                ),
                const SizedBox(height: AppSpace.m),
                Text(
                  'One file, locked with a passphrase only you know. Keep it in your drive or email it to yourself.',
                  style: t.bodyMedium,
                ),
                const SizedBox(height: AppSpace.gutter),
                FilledButton(
                  key: const ValueKey('backup-start'),
                  onPressed: _backup,
                  child: const Text('Back up now'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.m),
        staggered(
          1,
          Slab(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _Disc(icon: LucideIcons.fileDown, color: c.ink2),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: Text('Restore from a file', style: t.titleMedium),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.m),
                Text(
                  'You see what would be added first. Restoring only adds: nothing you have now is changed or deleted.',
                  style: t.bodyMedium,
                ),
                if (_fileError != null) ...[
                  const SizedBox(height: AppSpace.m),
                  InlineMessage(
                    message: _fileError!,
                    icon: Icons.error_outline,
                    warn: true,
                  ),
                ],
                if (_restored) ...[
                  const SizedBox(height: AppSpace.m),
                  const InlineMessage(
                    message: 'Restored. Your accounts and transactions are up to date.',
                    icon: Icons.check_circle_outline,
                  ),
                ],
                const SizedBox(height: AppSpace.gutter),
                OutlinedButton(
                  key: const ValueKey('restore-start'),
                  onPressed: _picking ? null : _restore,
                  child: Text(_picking ? 'Opening…' : 'Choose a backup file'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.l),
        staggered(
          2,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            child: Text(
              'A backup holds your accounts, transactions, budgets, goals, loans and rules. It never holds your API '
              'key or the bank messages the app captured. If you lose the passphrase, nobody can open the file.',
              style: t.bodySmall,
            ),
          ),
        ),
        const SizedBox(height: AppSpace.tabBarClearance),
      ],
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.icon, required this.color});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color.withValues(alpha: 0.16),
    ),
    child: SizedBox(
      width: AppSizes.tile,
      height: AppSizes.tile,
      child: Icon(icon, size: 20, color: color),
    ),
  );
}
