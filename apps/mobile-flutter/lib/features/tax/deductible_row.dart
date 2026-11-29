import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/idempotency.dart';
import '../../core/api/models.dart';
import '../../core/api/tax_api.dart';
import '../../core/tax.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// What a transaction's tax setting says in a word: follows its category (null), always, or never.
String deductibleWord(bool? v) => switch (v) {
  null => 'Automatic',
  true => 'Yes',
  false => 'No',
};

/// The "Tax deductible" row on an expense's details. Tapping it opens a short list: Automatic (the category decides),
/// Always deductible, Never deductible. Only for expenses; income and transfers are never deductible.
class TaxDeductibleRow extends ConsumerStatefulWidget {
  const TaxDeductibleRow({super.key, required this.txn});
  final LedgerTransaction txn;

  @override
  ConsumerState<TaxDeductibleRow> createState() => _TaxDeductibleRowState();
}

class _TaxDeductibleRowState extends ConsumerState<TaxDeductibleRow> {
  late bool? _value = widget.txn.deductible;
  bool _busy = false;
  String? _error;

  @override
  void didUpdateWidget(TaxDeductibleRow old) {
    super.didUpdateWidget(old);
    // The details were rebuilt with a fresh row (reloaded list, edited expense): take what it says now, or the
    // "unchanged" check below could swallow a real change.
    if (old.txn.deductible != widget.txn.deductible && !_busy) _value = widget.txn.deductible;
  }

  Future<void> _pick() async {
    if (_busy) return;
    Haptics.select();
    final picked = await showAppSheet<_Pick>(
      context,
      detents: false,
      builder: (_) => _DeductibleChoiceSheet(current: _value),
    );
    if (picked == null || picked.value == _value || !mounted) return;
    // Taken now: the sheet this row is in may be closed before the answer comes back.
    final container = ProviderScope.containerOf(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await ref
          .read(taxApiProvider)
          .setDeductible(widget.txn.id, deductible: picked.value, idempotencyKey: newIdempotencyKey());
      // The year's figures moved; the screen and the Plan tile load again.
      container.invalidate(taxSummaryProvider);
      if (!mounted) return;
      setState(() {
        _value = saved;
        _busy = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = taxErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // A split purchase is several rows; one flag on one line would be wrong for the rest. Its lines follow their
    // categories (the person marks categories in Tax year).
    if (widget.txn.splitGroupId != null) {
      return const ListRow(title: 'Tax deductible', subtitle: 'Set per category for split purchases');
    }
    return _row();
  }

  Widget _row() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ListRow(
        title: 'Tax deductible',
        value: _busy ? 'Saving…' : deductibleWord(_value),
        chevron: true,
        onTap: _busy ? null : _pick,
        semanticsLabel: 'Tax deductible, ${deductibleWord(_value)}',
      ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.s),
          child: InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
        ),
    ],
  );
}

/// The answer of the choice sheet. A box, so "Automatic" (null) is told apart from closing the sheet.
class _Pick {
  const _Pick(this.value);
  final bool? value;
}

class _DeductibleChoiceSheet extends StatelessWidget {
  const _DeductibleChoiceSheet({required this.current});
  final bool? current;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget option(bool? v, String title, String subtitle) => ListRow(
      title: title,
      subtitle: subtitle,
      trailing: v == current ? Icon(Icons.check_rounded, color: context.colors.ink) : null,
      semanticsLabel: '$title. $subtitle${v == current ? '. Selected' : ''}',
      onTap: () => Navigator.of(context).pop(_Pick(v)),
    );
    // The list scrolls inside the sheet, so at 200% text the three options are never cut off.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHeader(title: 'Tax deductible'),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xs, AppSpace.gutter, AppSpace.s),
                child: Text('Decides whether this expense counts in your tax year summary.', style: t.bodyMedium),
              ),
              option(null, 'Automatic', 'Follows its category'),
              option(true, 'Always deductible', 'Counts whatever its category'),
              option(false, 'Never deductible', 'Left out whatever its category'),
              const SizedBox(height: AppSpace.l),
            ],
          ),
        ),
      ],
    );
  }
}
