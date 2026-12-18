import 'package:flutter/material.dart';
import '../../core/api/api_error.dart' show ApiException;
import '../../core/mask.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../haptics.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Inline status/error line (status lives in the UI, not in alerts).
class InlineMessage extends StatelessWidget {
  const InlineMessage({
    super.key,
    required this.message,
    this.icon = LucideIcons.info,
    this.warn = false,
    this.action,
  });
  final String message;
  final IconData icon;
  final bool warn;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    if (message == ApiException.notConnectedMessage) return const SizedBox.shrink(); // see ErrorState
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.gutter),
        decoration: BoxDecoration(
          color: warn ? c.warningSurface : Color.alphaBlend(c.card2, c.bg),
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 20, color: warn ? c.onWarningSurface : c.ink2),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: warn ? c.onWarningSurface : c.ink),
                  ),
                ),
              ],
            ),
            if (action != null) Padding(padding: const EdgeInsets.only(top: 8), child: action),
          ],
        ),
      ),
    );
  }
}

/// Mono block for raw message text.
class RawTextBlock extends StatefulWidget {
  const RawTextBlock({super.key, required this.text, this.label, this.mask = false});
  final String? text;
  final String? label;

  /// Hide long digit runs (card and account numbers) until the person asks
  /// to see the whole message. Used next to the parsed fields in review.
  final bool mask;

  @override
  State<RawTextBlock> createState() => _RawTextBlockState();
}

class _RawTextBlockState extends State<RawTextBlock> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final raw = widget.text;
    final masked = raw != null && widget.mask && !_revealed ? maskSensitiveDigits(raw) : raw;
    final canReveal = raw != null && widget.mask && maskSensitiveDigits(raw) != raw;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.gutter),
      decoration: BoxDecoration(
        color: Color.alphaBlend(c.card2, c.bg),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: c.line2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.label != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(widget.label!, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c.ink2)),
            ),
          SelectableText(
            masked ?? 'Original message unavailable.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontFamily: kMonoFamily, color: raw == null ? c.ink3 : c.ink),
          ),
          if (canReveal)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  Haptics.select();
                  setState(() => _revealed = !_revealed);
                },
                child: Text(_revealed ? 'Hide numbers' : 'Show full message'),
              ),
            ),
        ],
      ),
    );
  }
}
