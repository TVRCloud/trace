import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/backup_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/backup.dart';
import '../../core/realtime/realtime_dispatcher.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'count_rows.dart';
import 'passphrase_field.dart';
import 'step_body.dart';

/// Open [file] with its passphrase, show what a restore would add, then add it. Returns true when rows were
/// restored (the screen can say so).
Future<bool?> showRestoreSheet(BuildContext context, BackupFile file) =>
    showAppSheet<bool>(
      context,
      detents: false,
      builder: (_) => RestoreSheet(file: file),
    );

enum _Step { passphrase, preview, done }

/// Three steps in one sheet: the passphrase, a check that writes nothing (a dry run) with the counts and the
/// server's warnings, and the restore itself. A restore only adds rows; what is already here is kept as it is.
/// One idempotency key covers the real restore, so tapping Restore again after a dropped connection applies it
/// once. The passphrase lives in one text box that is cleared when the sheet closes and is never logged.
class RestoreSheet extends ConsumerStatefulWidget {
  const RestoreSheet({super.key, required this.file});
  final BackupFile file;

  @override
  ConsumerState<RestoreSheet> createState() => _RestoreSheetState();
}

class _RestoreSheetState extends ConsumerState<RestoreSheet> {
  final _pass = TextEditingController();
  final String _key = newIdempotencyKey();
  _Step _step = _Step.passphrase;
  SavePhase _phase = SavePhase.idle;
  RestoreReport? _report;
  String? _error;

  bool get _busy => _phase == SavePhase.busy;
  bool get _valid =>
      _pass.text.length >= minPassphraseLength &&
      _pass.text.length <= maxPassphraseLength;

  @override
  void initState() {
    super.initState();
    _pass.addListener(_changed);
  }

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    // The listener goes first: clearing the box notifies it, and the state is already gone.
    _pass.removeListener(_changed);
    _pass.clear();
    _pass.dispose();
    super.dispose();
  }

  /// The dry run: opens the file and counts, writes nothing.
  Future<void> _check() async {
    if (!_valid || _busy) return;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final report = await ref
          .read(backupApiProvider)
          .restore(widget.file, _pass.text, dryRun: true);
      Haptics.select();
      if (!mounted) return;
      setState(() {
        _report = report;
        _phase = SavePhase.idle;
        _step = _Step.preview;
      });
    } catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _error = backupErrorText(e, restoring: true);
      });
    }
  }

  /// The real restore, then a refresh of everything the app shows.
  Future<void> _restore() async {
    if (_busy) return;
    final dispatcher = ref.read(realtimeDispatcherProvider);
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final report = await ref
          .read(backupApiProvider)
          .restore(widget.file, _pass.text, dryRun: false, key: _key);
      _pass.clear();
      Haptics.success();
      // The rows are in whether or not this sheet is still open, so the refresh does not wait for it.
      dispatcher.requestFull(delay: Duration.zero);
      if (!mounted) return;
      setState(() {
        _report = report;
        _phase = SavePhase.done;
      });
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) setState(() => _step = _Step.done);
    } catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _error = backupErrorText(e, restoring: true);
      });
    }
  }

  void _close() => Navigator.of(context).pop(_step == _Step.done);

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
              title: switch (_step) {
                _Step.passphrase => 'Restore backup',
                _Step.preview => 'Preview',
                _Step.done => 'Restored',
              },
              leading: _step == _Step.done
                  ? null
                  : SheetAction('Cancel', onPressed: _busy ? null : _close),
              trailing: _step == _Step.done
                  ? SheetAction('Done', strong: true, onPressed: _close)
                  : null,
            ),
            Flexible(
              child: AnimatedSwitcher(
                duration: Motion.of(context, Motion.base),
                switchInCurve: Motion.settle,
                switchOutCurve: Curves.easeIn,
                child: switch (_step) {
                  _Step.passphrase => KeyedSubtree(
                    key: const ValueKey('pass'),
                    child: _passphrase(context),
                  ),
                  _Step.preview => KeyedSubtree(
                    key: const ValueKey('preview'),
                    child: _preview(context),
                  ),
                  _Step.done => KeyedSubtree(
                    key: const ValueKey('done'),
                    child: _done(context),
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _passphrase(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final made = widget.file.createdAt;
    return StepBody(
      action: ProgressButton(
        label: 'Check backup',
        doneLabel: 'Opened',
        phase: _phase,
        onPressed: _valid ? _check : null,
      ),
      children: [
        Row(
          children: [
            Icon(LucideIcons.fileLock, size: 20, color: c.ink2),
            const SizedBox(width: AppSpace.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.file.name,
                    style: t.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (made != null)
                    Text(
                      'Made ${DateFormat.yMMMd().add_jm().format(made)}',
                      style: t.bodySmall,
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.l),
        Text('Type the passphrase', style: t.titleLarge),
        const SizedBox(height: AppSpace.xs),
        Text(
          'This is the passphrase you chose when you made the backup. Nothing is changed yet: next you will '
          'see what a restore would add.',
          style: t.bodyMedium,
        ),
        const SizedBox(height: AppSpace.l),
        PassphraseField(
          fieldKey: const ValueKey('restore-pass'),
          controller: _pass,
          label: 'Passphrase',
          enabled: !_busy,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _check(),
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

  Widget _summary(BuildContext context, RestoreReport r, {required bool done}) {
    final t = Theme.of(context).textTheme;
    final made = r.createdAt ?? widget.file.createdAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: CountFigure(r.toCreate)),
        const SizedBox(height: AppSpace.xs),
        Text(
          done
              ? '${r.toCreate == 1 ? 'row' : 'rows'} added'
              : r.toCreate == 0
              ? 'Nothing new in this backup'
              : '${r.toCreate == 1 ? 'row' : 'rows'} will be added',
          style: t.bodyMedium,
          textAlign: TextAlign.center,
        ),
        if (made != null) ...[
          const SizedBox(height: 2),
          Text(
            'From a backup made ${DateFormat.yMMMd().add_jm().format(made)}',
            style: t.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: AppSpace.l),
        RestoreRows(counts: r.counts),
        if (!done &&
            r.baseCurrency?.willSet == true &&
            r.baseCurrency?.inBackup != null) ...[
          const SizedBox(height: AppSpace.m),
          InlineMessage(
            message:
                'Your base currency will be set to ${r.baseCurrency!.inBackup}, the one this backup was made with.',
            icon: Icons.info_outline,
          ),
        ],
        if (r.warnings.isNotEmpty) ...[
          const SizedBox(height: AppSpace.m),
          for (final w in r.warnings) ...[
            InlineMessage(message: w, icon: Icons.info_outline, warn: true),
            const SizedBox(height: AppSpace.s),
          ],
        ],
      ],
    );
  }

  Widget _preview(BuildContext context) {
    final r = _report!;
    final t = Theme.of(context).textTheme;
    final nothing = r.toCreate == 0;
    return StepBody(
      action: nothing
          ? OutlinedButton(onPressed: _close, child: const Text('Close'))
          : ProgressButton(
              label:
                  'Restore ${r.toCreate} ${r.toCreate == 1 ? 'row' : 'rows'}',
              doneLabel: 'Restored',
              phase: _phase,
              onPressed: _restore,
            ),
      children: [
        _summary(context, r, done: false),
        const SizedBox(height: AppSpace.s),
        Text(
          'Restoring only adds. Everything you have now stays as it is, and nothing is deleted or changed.',
          style: t.bodyMedium,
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

  Widget _done(BuildContext context) {
    final r = _report!;
    final c = context.colors;
    return StepBody(
      children: [
        Center(
          child: Container(
            width: AppSizes.tileLg,
            height: AppSizes.tileLg,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.income.withValues(alpha: 0.14),
            ),
            child: Icon(
              LucideIcons.check,
              size: 28,
              color: c.income,
              semanticLabel: 'Restored',
            ),
          ),
        ),
        const SizedBox(height: AppSpace.m),
        _summary(context, r, done: true),
      ],
    );
  }
}
