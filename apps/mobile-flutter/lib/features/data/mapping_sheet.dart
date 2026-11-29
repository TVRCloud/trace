import 'package:flutter/material.dart';

import '../../core/api/data_api.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// What the columns sheet hands back.
typedef ColumnChoice = ({ImportMapping mapping, AmountSign? sign});

/// "Match your columns": which column of the file is the date, the amount and the rest. [initial] is what the server
/// guessed; [missing] names what it could not find.
Future<ColumnChoice?> showMappingSheet(
  BuildContext context, {
  required List<String> headers,
  required ImportMapping initial,
  AmountSign? sign,
  List<String> missing = const [],
}) => showAppSheet<ColumnChoice>(
  context,
  detents: false,
  builder: (_) => MappingSheet(
    headers: headers,
    initial: initial,
    sign: sign,
    missing: missing,
  ),
);

class MappingSheet extends StatefulWidget {
  const MappingSheet({
    super.key,
    required this.headers,
    required this.initial,
    this.sign,
    this.missing = const [],
  });
  final List<String> headers;
  final ImportMapping initial;
  final AmountSign? sign;
  final List<String> missing;

  @override
  State<MappingSheet> createState() => _MappingSheetState();
}

class _MappingSheetState extends State<MappingSheet> {
  late ImportMapping _m = widget.initial;
  late bool _split =
      widget.initial.amount == null &&
      (widget.initial.debit != null || widget.initial.credit != null);
  late AmountSign _sign = widget.sign ?? AmountSign.signed;

  Future<void> _pick(
    String title,
    String? current, {
    required bool optional,
    required ValueChanged<String?> set,
  }) async {
    Haptics.select();
    final r = await showAppSheet<({String? header})>(
      context,
      detents: false,
      builder: (_) => _HeaderPicker(
        title: title,
        headers: widget.headers,
        current: current,
        optional: optional,
      ),
    );
    if (r != null && mounted) setState(() => set(r.header));
  }

  Widget _row(
    String title,
    String? value, {
    required bool optional,
    required ValueChanged<String?> set,
    String? hint,
  }) => ListRow(
    title: title,
    subtitle: value == null ? hint : null,
    value: value ?? (optional ? 'Not used' : 'Choose'),
    warn: !optional && value == null,
    chevron: true,
    onTap: () => _pick(title, value, optional: optional, set: set),
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final complete = _m.isComplete;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: 'Match your columns',
            leading: SheetAction(
              'Cancel',
              onPressed: () => Navigator.of(context).pop(),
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
                  Text(
                    widget.missing.isEmpty
                        ? 'Check which column holds what. The first row of your file names them.'
                        : 'The app could not tell which column is the ${_missingWords(widget.missing)}. Choose them from your file.',
                    style: t.bodyMedium,
                  ),
                  GroupedSection(
                    header: 'Date and amount',
                    children: [
                      _row(
                        'Date',
                        _m.date,
                        optional: false,
                        set: (v) => _m = _m.copyWith(date: v),
                      ),
                      if (!_split)
                        _row(
                          'Amount',
                          _m.amount,
                          optional: false,
                          set: (v) => _m = _m.copyWith(amount: v),
                        )
                      else ...[
                        _row(
                          'Money out',
                          _m.debit,
                          optional: false,
                          hint: 'Debit or withdrawal',
                          set: (v) => _m = _m.copyWith(debit: v),
                        ),
                        _row(
                          'Money in',
                          _m.credit,
                          optional: false,
                          hint: 'Credit or deposit',
                          set: (v) => _m = _m.copyWith(credit: v),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpace.m),
                  SegmentedPills<bool>(
                    values: const [false, true],
                    labelOf: (v) =>
                        v ? 'Money in and out' : 'One amount column',
                    selected: _split,
                    onChanged: (v) => setState(() {
                      _split = v;
                      _m = v
                          ? _m.copyWith(amount: null)
                          : _m.copyWith(debit: null, credit: null);
                    }),
                  ),
                  if (!_split) ...[
                    const SizedBox(height: AppSpace.m),
                    SegmentedPills<AmountSign>(
                      values: AmountSign.values,
                      labelOf: (v) => switch (v) {
                        AmountSign.signed => 'Minus is spending',
                        AmountSign.expense => 'All spending',
                        AmountSign.income => 'All income',
                      },
                      selected: _sign,
                      onChanged: (v) => setState(() => _sign = v),
                    ),
                  ],
                  GroupedSection(
                    header: 'Optional',
                    footer:
                        'Leave a field unused and the app fills it in itself.',
                    children: [
                      _row(
                        'Description',
                        _m.description,
                        optional: true,
                        set: (v) => _m = _m.copyWith(description: v),
                      ),
                      _row(
                        'Category',
                        _m.category,
                        optional: true,
                        set: (v) => _m = _m.copyWith(category: v),
                      ),
                      _row(
                        'Type',
                        _m.type,
                        optional: true,
                        hint: 'Spending or income',
                        set: (v) => _m = _m.copyWith(type: v),
                      ),
                      _row(
                        'Note',
                        _m.note,
                        optional: true,
                        set: (v) => _m = _m.copyWith(note: v),
                      ),
                      _row(
                        'Tags',
                        _m.tags,
                        optional: true,
                        set: (v) => _m = _m.copyWith(tags: v),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.l),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: complete
                          ? () => Navigator.of(context)
                                .pop((mapping: _m, sign: _split ? null : _sign))
                          : null,
                      child: const Text('Read the file'),
                    ),
                  ),
                  if (!complete)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.s),
                      child: Text(
                        'Choose a date and an amount (or money out and money in) to continue.',
                        style: t.bodySmall?.copyWith(color: c.ink3),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _missingWords(List<String> missing) {
    final words = [
      for (final m in missing)
        switch (m) {
          'amount' => 'amount',
          'debit' => 'money out',
          'credit' => 'money in',
          _ => m,
        },
    ];
    return words.length <= 1
        ? words.join()
        : '${words.sublist(0, words.length - 1).join(', ')} or ${words.last}';
  }
}

class _HeaderPicker extends StatelessWidget {
  const _HeaderPicker({
    required this.title,
    required this.headers,
    required this.current,
    required this.optional,
  });
  final String title;
  final List<String> headers;
  final String? current;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: title,
            leading: SheetAction(
              'Cancel',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.gutter,
                0,
                AppSpace.gutter,
                AppSpace.m,
              ),
              child: GroupedSection(
                dividerIndent: AppSpace.gutter,
                children: [
                  if (optional)
                    ListRow(
                      title: 'Not used',
                      trailing: current == null
                          ? Icon(Icons.check_rounded, color: c.primary)
                          : null,
                      onTap: () => Navigator.of(context).pop((header: null)),
                    ),
                  for (final h in headers)
                    ListRow(
                      title: h.isEmpty ? '(no name)' : h,
                      trailing: current == h
                          ? Icon(Icons.check_rounded, color: c.primary)
                          : null,
                      semanticsLabel: current == h ? '$h, selected' : h,
                      onTap: () => Navigator.of(context).pop((header: h)),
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
