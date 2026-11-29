import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/backup_api.dart';
import '../../core/backup.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'count_rows.dart';
import 'passphrase_field.dart';
import 'step_body.dart';

/// "expense-tracker-backup-2026-10-24.etbackup".
String backupFileName(DateTime when) =>
    'expense-tracker-backup-${DateFormat('yyyy-MM-dd').format(when)}.etbackup';

/// Choose a passphrase, make the backup, then hand the file over. Closes with nothing; the file is only ever
/// shared from here.
Future<void> showBackupSheet(BuildContext context) => showAppSheet<void>(
  context,
  detents: false,
  builder: (_) => const BackupSheet(),
);

enum _Step { passphrase, ready }

/// Two steps in one sheet. The passphrase is typed twice (a typo here means a backup nobody can open), checked
/// for length and strength, sent in one request and cleared as soon as the server answers. The answer stays in
/// this sheet only: the file is offered to the share sheet, and a temporary copy is removed when the sheet closes.
class BackupSheet extends ConsumerStatefulWidget {
  const BackupSheet({super.key});

  @override
  ConsumerState<BackupSheet> createState() => _BackupSheetState();
}

class _BackupSheetState extends ConsumerState<BackupSheet> {
  final _pass = TextEditingController();
  final _again = TextEditingController();
  final _againFocus = FocusNode();
  late final BackupFiles _files;
  _Step _step = _Step.passphrase;
  SavePhase _phase = SavePhase.idle;
  BackupMade? _made;
  String? _error;
  String? _shareError;
  bool _sharing = false;

  bool get _busy => _phase == SavePhase.busy;
  bool get _long => _pass.text.length >= minPassphraseLength;
  bool get _match => _pass.text == _again.text;
  bool get _valid =>
      _long && _match && _pass.text.length <= maxPassphraseLength;

  @override
  void initState() {
    super.initState();
    // Held in a field so the share does not read `ref` after the sheet is gone.
    _files = ref.read(backupFilesProvider);
    _pass.addListener(_changed);
    _again.addListener(_changed);
  }

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    // The passphrase leaves memory as far as Dart allows. The listeners go first: clearing a box notifies them, and
    // the state is already gone. The temporary file stays (the app it was shared with may still be reading it) and
    // is removed by the next share or the sweep when the app starts.
    _pass.removeListener(_changed);
    _again.removeListener(_changed);
    _pass.clear();
    _again.clear();
    _pass.dispose();
    _again.dispose();
    _againFocus.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    if (!_valid || _busy) return;
    final passphrase = _pass.text;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final made = await ref.read(backupApiProvider).create(passphrase);
      _pass.clear();
      _again.clear();
      Haptics.success();
      if (!mounted) return;
      setState(() {
        _made = made;
        _phase = SavePhase.done;
      });
      // Let the check land, then show the locked file.
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) setState(() => _step = _Step.ready);
    } catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _error = backupErrorText(e, restoring: false);
      });
    }
  }

  Future<void> _share() async {
    final made = _made;
    if (made == null || _sharing) return;
    setState(() {
      _sharing = true;
      _shareError = null;
    });
    try {
      await _files.share(backupFileName(made.createdAt), made.file);
    } catch (_) {
      if (mounted) {
        setState(
          () => _shareError = "Couldn't open the share sheet. Try again.",
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              title: _step == _Step.passphrase ? 'Backup' : 'Backup ready',
              leading: _step == _Step.passphrase
                  ? SheetAction(
                      'Cancel',
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                    )
                  : null,
              trailing: _step == _Step.ready
                  ? SheetAction(
                      'Done',
                      strong: true,
                      onPressed: () => Navigator.of(context).pop(),
                    )
                  : null,
            ),
            Flexible(
              child: AnimatedSwitcher(
                duration: Motion.of(context, Motion.base),
                switchInCurve: Motion.settle,
                switchOutCurve: Curves.easeIn,
                child: _step == _Step.passphrase
                    ? KeyedSubtree(
                        key: const ValueKey('form'),
                        child: _form(context),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('ready'),
                        child: _ready(context),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StepBody(
      action: ProgressButton(
        label: 'Make backup',
        doneLabel: 'Locked',
        phase: _phase,
        onPressed: _valid ? _make : null,
      ),
      children: [
        Text('Choose a passphrase', style: t.titleLarge),
        const SizedBox(height: AppSpace.xs),
        Text(
          'It locks the file. Only this passphrase opens it. We never store it, so if you lose it the backup '
          "can't be opened by anyone, including us.",
          style: t.bodyMedium,
        ),
        const SizedBox(height: AppSpace.l),
        PassphraseField(
          fieldKey: const ValueKey('backup-pass'),
          controller: _pass,
          label: 'Passphrase',
          enabled: !_busy,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _againFocus.requestFocus(),
        ),
        const SizedBox(height: AppSpace.s),
        StrengthMeter(
          strength: passphraseStrength(_pass.text),
          empty: _pass.text.isEmpty,
        ),
        const SizedBox(height: AppSpace.m),
        PassphraseField(
          fieldKey: const ValueKey('backup-again'),
          controller: _again,
          focusNode: _againFocus,
          label: 'Type it again',
          enabled: !_busy,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _make(),
          errorText: _again.text.isNotEmpty && !_match
              ? "These don't match yet"
              : null,
        ),
        const SizedBox(height: AppSpace.l),
        const _Facts(
          icon: LucideIcons.lock,
          title: 'In the file',
          text: 'Accounts, transactions, budgets, goals, loans, rules, sinking funds, investments and what you added by hand.',
        ),
        const SizedBox(height: AppSpace.m),
        const _Facts(
          icon: LucideIcons.shieldOff,
          title: 'Never in the file',
          text: 'Your API key, sign-in sessions and the bank messages the app captured.',
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpace.m),
          InlineMessage(
            message: _error!,
            icon: Icons.error_outline,
            warn: true,
          ),
        ],
      ],
    );
  }

  Widget _ready(BuildContext context) {
    final made = _made!;
    final t = Theme.of(context).textTheme;
    final when = DateFormat.yMMMd().add_jm().format(made.createdAt);
    return StepBody(
      action: FilledButton.icon(
        key: const ValueKey('backup-share'),
        onPressed: _sharing ? null : _share,
        icon: const Icon(LucideIcons.share, size: 18),
        label: const Text('Share backup file'),
      ),
      children: [
        const Center(child: _LockMark(key: ValueKey('lock-mark'))),
        const SizedBox(height: AppSpace.m),
        Center(child: CountFigure(made.total)),
        const SizedBox(height: AppSpace.xs),
        Text(
          '${made.total == 1 ? 'row' : 'rows'} locked in one file, $when',
          style: t.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpace.l),
        MadeRows(counts: made.counts),
        for (final w in made.warnings) ...[
          const SizedBox(height: AppSpace.m),
          InlineMessage(message: w, icon: Icons.info_outline, warn: true),
        ],
        if (made.omittedTotal > 0) ...[
          const SizedBox(height: AppSpace.m),
          InlineMessage(
            message:
                '${made.omittedTotal} ${made.omittedTotal == 1 ? 'row' : 'rows'} could not be included.',
            icon: Icons.info_outline,
            warn: true,
          ),
        ],
        const SizedBox(height: AppSpace.l),
        Text(
          'Keep the file somewhere you trust, like your cloud drive or your email. It is useless without the '
          'passphrase, so keep that somewhere else.',
          style: t.bodyMedium,
        ),
        if (_shareError != null) ...[
          const SizedBox(height: AppSpace.m),
          InlineMessage(
            message: _shareError!,
            icon: Icons.error_outline,
            warn: true,
          ),
        ],
      ],
    );
  }
}

/// A short fact with an icon: what is in the file, what is not.
class _Facts extends StatelessWidget {
  const _Facts({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 18, color: c.ink2),
          ),
          const SizedBox(width: AppSpace.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleSmall),
                const SizedBox(height: 2),
                Text(text, style: t.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// An open padlock that clicks shut once when the file appears. Still under "remove animations".
class _LockMark extends StatelessWidget {
  const _LockMark({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, Motion.slow),
      curve: Motion.settle,
      builder: (_, v, _) => Semantics(
        label: 'Backup locked',
        image: true,
        child: Container(
          width: AppSizes.tileLg,
          height: AppSizes.tileLg,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.income.withValues(alpha: 0.14 * v),
          ),
          child: Transform.scale(
            scale: 0.8 + 0.2 * v,
            child: Icon(
              v < 0.45 ? LucideIcons.lockOpen : LucideIcons.lock,
              size: 28,
              color: c.income,
            ),
          ),
        ),
      ),
    );
  }
}
