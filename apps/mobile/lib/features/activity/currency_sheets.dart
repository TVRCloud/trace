import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/currencies_api.dart';
import '../../core/money.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// "1 USD = ₹83.33": [rate] is base units per one unit of [code]. Four
/// decimals for a small rate (yen), two for the rest, so the line stays short.
String rateLabel(String code, double rate, String base) {
  final digits = rate >= 1 ? 2 : (rate >= 0.01 ? 4 : 6);
  return '1 ${code.toUpperCase()} = ${currencySymbol(base)}${rate.toStringAsFixed(digits)}';
}

/// The result of [showCurrencyPicker].
class CurrencyChoice {
  const CurrencyChoice(this.code);
  final String code;
}

/// Sheet listing the currencies the server accepts, the base one first, with
/// a search field (code or name). A check marks [selected]. Null when dismissed.
Future<CurrencyChoice?> showCurrencyPicker(
  BuildContext context, {
  required CurrencyTable table,
  required String selected,
  String title = 'Currency',
}) => showAppSheet<CurrencyChoice>(
  context,
  builder: (_) => _CurrencyPicker(table: table, selected: selected, title: title),
);

class _CurrencyPicker extends StatefulWidget {
  const _CurrencyPicker({required this.table, required this.selected, required this.title});
  final CurrencyTable table;
  final String selected;
  final String title;

  @override
  State<_CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<_CurrencyPicker> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<CurrencyOption> get _shown {
    final q = _query.text.trim().toLowerCase();
    final all = [...widget.table.currencies];
    // The base currency first, then A to Z.
    all.sort((a, b) {
      if (a.code == widget.table.base) return -1;
      if (b.code == widget.table.base) return 1;
      return a.code.compareTo(b.code);
    });
    if (q.isEmpty) return all;
    return [
      for (final c in all)
        if (c.code.toLowerCase().contains(q) || c.name.toLowerCase().contains(q)) c,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final shown = _shown;
    return Column(
      children: [
        SheetHeader(
          title: widget.title,
          leading: SheetAction('Cancel', onPressed: () => Navigator.of(context).pop()),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.s),
          child: TextField(
            controller: _query,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Search by code or name',
              prefixIcon: Icon(LucideIcons.search, size: 18),
            ),
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? Center(child: Text('No currency matches that.', style: t.bodyMedium))
              : ListView(
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.gutter,
                    0,
                    AppSpace.gutter,
                    AppSpace.l + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    GroupedSection(
                      children: [
                        for (final o in shown)
                          Semantics(
                            selected: o.code == widget.selected,
                            child: ListRow(
                              key: ValueKey('currency-${o.code}'),
                              leading: _Sign(code: o.code),
                              title: '${o.code}  ${o.name}',
                              subtitle: o.code == widget.table.base ? 'Your currency' : null,
                              semanticsLabel:
                                  '${o.name}, ${o.code}${o.code == widget.table.base ? ', your currency' : ''}',
                              trailing: SizedBox(
                                width: 24,
                                child: o.code == widget.selected
                                    ? Icon(Icons.check_rounded, color: c.ink, size: 22)
                                    : null,
                              ),
                              onTap: () {
                                Haptics.select();
                                Navigator.of(context).pop(CurrencyChoice(o.code));
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// The sign of a currency in a soft disc: "$", "€", "¥"; the code's first
/// letters where there is no short sign.
class _Sign extends StatelessWidget {
  const _Sign({required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sign = currencySymbol(code).trim();
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: RowIcon.size,
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.card2),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  sign.length > 3 ? sign.substring(0, 3) : sign,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(color: c.ink2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What [showRateSheet] returns: a typed rate, or [useServerRate] to drop it.
class RateChoice {
  const RateChoice(this.rate);

  /// Back to the server's rate.
  const RateChoice.useServerRate() : rate = null;
  final double? rate;
}

/// Parses a typed rate: positive, at most 8 decimals, 6 whole digits. Null for
/// anything else.
double? parseRate(String input) {
  final s = input.trim().replaceAll(',', '');
  if (!RegExp(r'^\d{1,6}(\.\d{1,8})?$').hasMatch(s)) return null;
  final v = double.parse(s);
  return v > 0 ? v : null;
}

/// Sheet to type your own exchange rate for one spend ("1 USD = ₹ ..."), with
/// today's server rate as the hint and a way back to it. Null when dismissed.
Future<RateChoice?> showRateSheet(
  BuildContext context, {
  required String code,
  required String base,
  required double? serverRate,
  required double? current,
}) => showAppSheet<RateChoice>(
  context,
  detents: false,
  builder: (_) => _RateSheet(code: code, base: base, serverRate: serverRate, current: current),
);

class _RateSheet extends StatefulWidget {
  const _RateSheet({required this.code, required this.base, required this.serverRate, required this.current});
  final String code;
  final String base;
  final double? serverRate;
  final double? current;

  @override
  State<_RateSheet> createState() => _RateSheetState();
}

class _RateSheetState extends State<_RateSheet> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.current == null ? '' : _plain(widget.current!),
  );

  static String _plain(double v) {
    final s = v.toStringAsFixed(8);
    return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  double? get _value => parseRate(_ctrl.text);
  bool get _invalid => _ctrl.text.trim().isNotEmpty && _value == null;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final server = widget.serverRate;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'Exchange rate',
            leading: SheetAction('Cancel', onPressed: () => Navigator.of(context).pop()),
            trailing: SheetAction(
              'Done',
              strong: true,
              onPressed: _value == null ? null : () => Navigator.of(context).pop(RateChoice(_value)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('1 ${widget.code} equals', style: t.bodyMedium),
                const SizedBox(height: AppSpace.s),
                TextField(
                  key: const Key('rateField'),
                  controller: _ctrl,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    hintText: server == null ? 'Type the rate' : _plain(server),
                    prefixText: currencySymbol(widget.base),
                    errorText: _invalid ? 'Enter a rate like 83.25' : null,
                  ),
                ),
                const SizedBox(height: AppSpace.s),
                Text(
                  server == null
                      ? 'There is no rate for ${widget.code} right now. Type the one you were charged.'
                      : "Today's rate is ${rateLabel(widget.code, server, widget.base)}. Your own rate only counts for this spend, and the server keeps it if it is close to today's.",
                  style: t.bodySmall?.copyWith(color: c.ink3),
                ),
                if (server != null) ...[
                  const SizedBox(height: AppSpace.m),
                  TextButton(
                    key: const Key('useServerRate'),
                    onPressed: () => Navigator.of(context).pop(const RateChoice.useServerRate()),
                    child: const Text("Use today's rate"),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
