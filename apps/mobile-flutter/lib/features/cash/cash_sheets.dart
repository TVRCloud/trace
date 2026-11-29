import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/cash_api.dart';
import '../../core/api/idempotency.dart';
import '../../core/cash.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../goals/goal_sheets.dart' show amountInput;

/// Set up the cash account (name, and the cash in hand right now). Returns
/// the server's answer, or null if closed.
Future<CashSummary?> showCashSetup(BuildContext context) =>
    showAppSheet<CashSummary>(
      context,
      detents: false,
      builder: (_) => const CashFormSheet(),
    );

/// Change the cash account's name and low-cash line. Returns the server's
/// answer, or null if closed.
Future<CashSummary?> showCashSettings(
  BuildContext context,
  CashSummary current,
) => showAppSheet<CashSummary>(
  context,
  detents: false,
  builder: (_) => CashFormSheet(current: current),
);

String _errorText(Object e) {
  if (e is! ApiException) return "Couldn't save. Try again.";
  if (isOldServer(e)) {
    return "This server can't track cash from the app yet. Update the server.";
  }
  return e.userMessage;
}

/// Whole rupees and paise from a field. Empty is null; unlike
/// [parseRupeesToPaise], a typed 0 counts (a low-cash line of nothing).
int? _paise(String text) {
  final s = text.trim();
  if (s.isEmpty) return null;
  return parseRupeesToPaise(s) ??
      (RegExp(r'^0+(\.0{1,2})?$').hasMatch(s) ? 0 : null);
}

/// One form for both jobs: with no [current] it sets cash up (name and the
/// cash you have now); with one it edits the name and the low-cash line.
class CashFormSheet extends ConsumerStatefulWidget {
  const CashFormSheet({super.key, this.current});
  final CashSummary? current;

  @override
  ConsumerState<CashFormSheet> createState() => _CashFormSheetState();
}

class _CashFormSheetState extends ConsumerState<CashFormSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.current?.account?.name ?? 'Cash',
  );
  late final TextEditingController _amount = TextEditingController(
    text: !_editing || widget.current!.lowBalanceIsDefault
        ? ''
        : paiseToInput(widget.current!.lowBalanceAt),
  );
  final _amountFocus = FocusNode();
  bool _useDefault = false;
  SavePhase _phase = SavePhase.idle;
  String? _error;
  int _shake = 0;

  /// One idempotency key per distinct save, so tapping Save again after a
  /// dropped connection is applied once.
  final Map<String, String> _keys = {};

  bool get _editing => widget.current != null;
  bool get _busy => _phase != SavePhase.idle;
  int? get _value => _paise(_amount.text);
  bool get _amountOk => _amount.text.trim().isEmpty || _value != null;
  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _name.text.trim().length <= 100 &&
      _amountOk;

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _amount]) {
      c.addListener(_changed);
    }
  }

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_valid || _busy) return;
    final name = _name.text.trim();
    final value = _value;
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final notifier = ref.read(cashProvider.notifier);
      final key = _keys.putIfAbsent(
        jsonEncode([_editing, name, value, _useDefault]),
        newIdempotencyKey,
      );
      final CashSummary saved;
      if (_editing) {
        final account = widget.current!.account!;
        saved = await notifier.save(
          name: name == account.name ? null : name,
          lowBalanceAt: _useDefault ? null : value,
          useDefaultLine: _useDefault,
          key: key,
        );
      } else {
        saved = await notifier.save(
          name: name,
          openingBalance: value,
          key: key,
        );
      }
      Haptics.success();
      if (!mounted) return;
      setState(() => _phase = SavePhase.done);
      // Let the check land before the sheet goes.
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _shake++;
        _error = _errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final cur = widget.current;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing ? 'Cash settings' : 'Set up cash',
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            ),
          ),
          Flexible(
            child: ScrollFade(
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
                    Semantics(
                      label: 'Name',
                      child: TextField(
                        key: const ValueKey('cash-name'),
                        controller: _name,
                        enabled: !_busy,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        onSubmitted: (_) => _amountFocus.requestFocus(),
                        maxLength: 100,
                        textAlign: TextAlign.center,
                        style: t.titleLarge,
                        decoration: InputDecoration(
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          counterText: '',
                          hintText: 'Name this account',
                          hintStyle: t.titleLarge?.copyWith(
                            color: c.ink3.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s),
                    HeroAmountField(
                      fieldKey: const ValueKey('cash-amount'),
                      controller: _amount,
                      focusNode: _amountFocus,
                      semanticLabel: _editing
                          ? 'Low-cash line'
                          : 'Cash in hand now',
                      enabled: !_busy,
                      inputFormatters: [amountInput],
                      onChanged: (_) => _useDefault = false,
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      _editing
                          ? (_amount.text.trim().isEmpty
                                ? (_useDefault || widget.current!.lowBalanceIsDefault
                                      ? 'Using the default line. Type an amount to set your own.'
                                      : 'Type an amount, or use the default line.')
                                : 'Low-cash line. You are told when cash drops to this or under.')
                          : 'Cash in hand now. Leave it empty to start at zero.',
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    if (_editing) ...[
                      const SizedBox(height: AppSpace.s),
                      Center(
                        child: TextButton(
                          onPressed:
                              _busy ||
                                  (cur!.lowBalanceIsDefault &&
                                      !_useDefault &&
                                      _amount.text.trim().isEmpty)
                              ? null
                              : () {
                                  _amount.clear();
                                  setState(() => _useDefault = true);
                                },
                          child: Text(
                            _useDefault
                                ? 'Using the default line'
                                : 'Use the default line',
                          ),
                        ),
                      ),
                    ],
                    AnimatedSize(
                      duration: Motion.of(context, Motion.base),
                      curve: Motion.settle,
                      alignment: Alignment.topCenter,
                      child: _error == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.only(top: AppSpace.m),
                              child: Shake(
                                trigger: _shake,
                                child: InlineMessage(
                                  warn: true,
                                  message: _error!,
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.s,
            ),
            child: SizedBox(
              width: double.infinity,
              child: ProgressButton(
                label: _editing ? 'Save' : 'Set up cash',
                doneLabel: _editing ? 'Saved' : 'Cash set up',
                phase: _phase,
                onPressed: _valid ? _save : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
