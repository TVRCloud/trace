import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../core/money.dart' show baseCurrencyCode;
import '../haptics.dart';
import '../motion.dart';
import '../sheet_kit.dart' show AmountGroupingFormatter;
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Applies one keypad press to an amount string: digits, one '.', at most
/// [decimals] decimals (2 for rupees; 0 for yen, so '.' does nothing; 3 for
/// dinar) and 9 whole digits; '<' deletes.
///
/// [current] may be grouped ("1,250"): the commas are ignored, so "1,250" + "5" is "12505" (see [applyKeypadGrouped]).
String applyKeypad(String current, String key, {int decimals = 2}) {
  current = current.replaceAll(',', '');
  if (key == '<') return current.isEmpty ? current : current.substring(0, current.length - 1);
  if (key == '.') {
    if (decimals == 0 || current.contains('.')) return current;
    return current.isEmpty ? '0.' : '$current.';
  }
  final dot = current.indexOf('.');
  if (dot >= 0 && current.length - dot > decimals) return current;
  if (dot < 0 && current.replaceAll(RegExp('^0+'), '').length >= 9) return current;
  if (current == '0') return key;
  return '$current$key';
}

/// [applyKeypad] for a field that shows grouped digits like `HeroAmountField` ("12,505"): a key that is refused
/// returns [current] untouched, so a caller can still tell "no" from a change with `next != current`.
String applyKeypadGrouped(String current, String key, {int decimals = 2}) {
  final plain = current.replaceAll(',', '');
  final next = applyKeypad(plain, key, decimals: decimals);
  if (next == plain) return current;
  return AmountGroupingFormatter.group(next, indian: baseCurrencyCode == 'INR');
}

/// 3x4 rounded number pad (the reference Pay screen).
class AmountKeypad extends StatelessWidget {
  const AmountKeypad({super.key, required this.onKey, this.enabled = true});
  final ValueChanged<String> onKey;
  final bool enabled;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['.', '0', '<'],
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget key(String k) {
      final label = switch (k) {
        '<' => 'Delete',
        '.' => 'Decimal point',
        _ => k,
      };
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Pressable(
            scale: 0.9,
            child: Material(
              color: Color.alphaBlend(c.card2, c.bg),
              borderRadius: BorderRadius.circular(AppRadii.md),
              child: InkWell(
                key: ValueKey('keypad-$k'),
                borderRadius: BorderRadius.circular(AppRadii.md),
                onTap: enabled
                    ? () {
                        Haptics.select();
                        onKey(k);
                      }
                    : null,
                child: SizedBox(
                  height: 50,
                  child: Center(
                    child: k == '<'
                        ? Icon(LucideIcons.delete, size: 20, color: c.ink)
                        : Text(k, style: moneyFor(context, MoneySize.medium)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Digits are short: cap them at 1.3x so the pad keeps its height at any system text size.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Column(
        children: [
          // 8 between keys and none outside them: the outer keys sit on the sheet's 16 column like the panel and button.
          for (final r in _rows) Row(spacing: AppSpace.s, children: [for (final k in r) Expanded(child: key(k))]),
        ],
      ),
    );
  }
}
