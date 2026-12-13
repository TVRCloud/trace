import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/api_error.dart';
import '../../core/money.dart';
import '../../core/offline/save_runner.dart';
import '../../shared/haptics.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../theme/tokens.dart';
import 'settings_conflict.dart';

/// A sheet to set a daily or weekly spend limit ([title] "Daily limit" or "Weekly limit"). [current] is what is
/// set now (paise) or null. [save] runs with the new amount, or null to clear the limit when the field is empty;
/// it may throw [ApiException], which is shown in the sheet. Closes with true once saved.
Future<bool?> showSpendLimitSheet(
  BuildContext context, {
  required String title,
  required String hint,
  required int? current,
  required Future<void> Function(int? paise) save,
}) => showAppSheet<bool>(
  context,
  detents: false,
  builder: (_) =>
      SpendLimitSheet(title: title, hint: hint, current: current, save: save),
);

class SpendLimitSheet extends StatefulWidget {
  const SpendLimitSheet({
    super.key,
    required this.title,
    required this.hint,
    required this.current,
    required this.save,
  });
  final String title;
  final String hint;
  final int? current;
  final Future<void> Function(int? paise) save;

  @override
  State<SpendLimitSheet> createState() => _SpendLimitSheetState();
}

class _SpendLimitSheetState extends State<SpendLimitSheet> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.current == null ? '' : paiseToInput(widget.current!),
  );
  SavePhase _phase = SavePhase.idle;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  bool get _busy => _phase != SavePhase.idle;
  bool get _empty => _amount.text.trim().isEmpty;
  int? get _paise => parseRupeesToPaise(_amount.text);

  /// A typed figure must be a positive amount; an empty field clears the limit.
  bool get _valid => _empty ? widget.current != null : _paise != null;

  Future<void> _submit() async {
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    // The shared save helper (ticket 56): retries a weak connection with the same value and catches every error,
    // so the button never stays spinning.
    final result = await SaveRunner().run<void>(() => widget.save(_empty ? null : _paise));
    if (result is! Saved<void>) {
      if (mounted) {
        Haptics.warn();
        setState(() {
          _phase = SavePhase.idle;
          _error = switch (result) {
            SaveFailed<void>(:final error) => error is ApiException ? error.plainMessage : "Couldn't save. Try again.",
            SaveConflict<void>(:final current) => settingsConflictText(const {}, current),
            SaveOffline<void>() => "Couldn't reach the server. Check your connection and try again.",
            _ => "Couldn't save. Try again.",
          };
        });
      }
      return;
    }
    Haptics.success();
    if (!mounted) return;
    setState(() => _phase = SavePhase.done);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final clearing = _empty && widget.current != null;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: widget.title,
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                AppSpace.s,
                AppSpace.gutter,
                AppSpace.m,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HeroAmountField(
                    fieldKey: const ValueKey('limit-amount'),
                    controller: _amount,
                    semanticLabel: widget.title,
                    enabled: !_busy,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                    ],
                    onChanged: (_) => setState(() => _error = null),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    widget.hint,
                    style: t.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpace.s),
                    Text(
                      _error!,
                      style: t.bodySmall?.copyWith(color: c.expense),
                      textAlign: TextAlign.center,
                    ),
                  ] else if (!_empty && _paise == null) ...[
                    const SizedBox(height: AppSpace.s),
                    Text(
                      'Enter an amount greater than 0, like 1000',
                      style: t.bodySmall?.copyWith(color: c.expense),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: AppSpace.l),
                  ProgressButton(
                    label: clearing ? 'Remove limit' : 'Save',
                    phase: _phase,
                    onPressed: _valid ? _submit : null,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
