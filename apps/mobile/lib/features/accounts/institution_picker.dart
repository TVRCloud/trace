import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/institutions.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/tokens.dart';

/// What the bank picker answered: [id] null is "Not listed".
class InstitutionChoice {
  const InstitutionChoice(this.id);
  final String? id;
}

/// The bank list for an account (`lib/core/institutions.dart`): a search field, "Not listed" first, then every bank
/// and provider with a check on [selectedId]. Returns null when dismissed.
Future<InstitutionChoice?> showInstitutionPicker(BuildContext context, {required String? selectedId}) =>
    showAppSheet<InstitutionChoice>(
      context,
      detents: false,
      builder: (_) => InstitutionPickerSheet(selectedId: selectedId),
    );

class InstitutionPickerSheet extends StatefulWidget {
  const InstitutionPickerSheet({super.key, required this.selectedId});
  final String? selectedId;

  @override
  State<InstitutionPickerSheet> createState() => _InstitutionPickerSheetState();
}

class _InstitutionPickerSheetState extends State<InstitutionPickerSheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _pick(String? id) {
    Haptics.select();
    Navigator.of(context).pop(InstitutionChoice(id));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final q = _search.text.trim().toLowerCase();
    // Every word typed must be in the name, short name or hints ("state bank", "amex"), as on the web's bank picker.
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final shown = [
      for (final i in institutions)
        if (words.every([i.name, i.short, ...i.hints].join(' ').toLowerCase().contains)) i,
    ];
    Widget check(bool on) =>
        SizedBox(width: 24, child: on ? Icon(LucideIcons.check, color: c.ink, size: 20) : null);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: 'Bank',
          leading: SheetAction('Cancel', onPressed: () => Navigator.of(context).pop()),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.m),
          child: TextField(
            key: const Key('bankSearch'),
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search banks',
              prefixIcon: const Icon(LucideIcons.search, size: 18),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(LucideIcons.circleX, size: 18),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
            children: [
              if (q.isEmpty) ...[
                GroupedSection(
                  children: [
                    Semantics(
                      selected: widget.selectedId == null,
                      child: ListRow(
                        key: const Key('bank-none'),
                        title: 'Not listed',
                        subtitle: 'No bank shown for this account',
                        trailing: check(widget.selectedId == null),
                        onTap: () => _pick(null),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.m),
              ],
              if (shown.isNotEmpty)
                GroupedSection(
                  dividerIndent: AppSpace.gutter,
                  children: [
                    for (final i in shown)
                      Semantics(
                        selected: widget.selectedId == i.id,
                        child: ListRow(
                          key: Key('bank-${i.id}'),
                          title: i.name,
                          trailing: check(widget.selectedId == i.id),
                          onTap: () => _pick(i.id),
                        ),
                      ),
                  ],
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.l),
                  child: Column(
                    children: [
                      Text('No bank matches "${_search.text.trim()}".', textAlign: TextAlign.center, style: t.bodyMedium),
                      TextButton(onPressed: () => _pick(null), child: const Text('Use Not listed')),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
