import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/api/models.dart';
import '../../core/api/plan_api.dart';
import '../../core/category_style.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/widgets/rows.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'plan_look.dart';

/// A preset chip: 48dp tall, a raised ink fill when picked.
class PlanSetupChip extends StatelessWidget {
  const PlanSetupChip({super.key, required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: on,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (on) return;
            Haptics.select();
            onTap();
          },
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
            decoration: BoxDecoration(color: on ? c.ink : c.card2, borderRadius: BorderRadius.circular(AppRadii.pill)),
            // Hugs its label: a bare alignment would stretch the chip across the Wrap.
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                style: t.labelLarge?.copyWith(
                  color: on ? c.bg : c.ink,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What each part of the split comes to: three figures with a colour tick and the word.
class PlanSetupSplitPreview extends StatelessWidget {
  const PlanSetupSplitPreview({super.key, required this.needs, required this.wants, required this.savings, required this.hidden});
  final bool hidden;
  final int needs;
  final int wants;
  final int savings;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final parts = [(Bucket.need, needs), (Bucket.want, wants), (Bucket.savings, savings)];
    Widget part(Bucket b, int v) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: bucketColor(b), shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(b.plural, style: t.bodySmall?.copyWith(color: c.ink2)),
          ],
        ),
        const SizedBox(height: 2),
        Text(planMoney(v, hidden), style: moneyFor(context, MoneySize.row)),
      ],
    );
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Semantics(
      label: [for (final (b, v) in parts) '${b.plural} ${planSpoken(v, hidden)}'].join(', '),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.m),
        decoration: BoxDecoration(color: c.card2, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: big
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, (b, v)) in parts.indexed) ...[
                    if (i > 0) const SizedBox(height: AppSpace.s),
                    part(b, v),
                  ],
                ],
              )
            : Row(children: [for (final (b, v) in parts) Expanded(child: part(b, v))]),
      ),
    );
  }
}

/// A row that opens a list inside the sheet, with a short summary under it.
class PlanSetupNavRow extends StatelessWidget {
  const PlanSetupNavRow({super.key, required this.title, required this.count, required this.onTap, required this.lines});
  final String title;
  final int count;
  final VoidCallback onTap;
  final List<({Color? color, String text})> lines;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$title, $count. ${lines.map((l) => l.text).join('. ')}',
      excludeSemantics: true,
      child: Pressable(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Haptics.select();
            onTap();
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget),
            padding: const EdgeInsets.all(AppSpace.gutter - 2),
            decoration: BoxDecoration(color: c.card2, borderRadius: BorderRadius.circular(AppRadii.row)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, l) in lines.indexed) ...[
                        if (i > 0) const SizedBox(height: AppSpace.xs),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (l.color != null) ...[
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(color: l.color, shape: BoxShape.circle),
                                ),
                              ),
                              const SizedBox(width: AppSpace.s),
                            ],
                            Expanded(child: Text(l.text, style: t.bodyMedium)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.s),
                Text('$count', style: t.titleSmall?.copyWith(color: c.ink2)),
                Icon(LucideIcons.chevronRight, size: 18, color: c.ink3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One expense category with a three-way bucket control; tapping the picked bucket again sets it to Not sorted.
class PlanSetupBucketRow extends StatelessWidget {
  const PlanSetupBucketRow({super.key, required this.category, required this.bucket, required this.onChanged});
  final Category category;
  final Bucket? bucket;
  final ValueChanged<Bucket?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final style = categoryStyleOf(category);
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final name = Row(
      children: [
        RowIcon(style.icon, color: style.color),
        const SizedBox(width: AppSpace.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(category.name, style: t.bodyLarge),
              Text(bucket?.label ?? 'Not sorted', style: t.bodySmall?.copyWith(color: c.ink2)),
            ],
          ),
        ),
      ],
    );
    final picker = BucketPicker(name: category.name, bucket: bucket, onChanged: onChanged, expand: big);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: big
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                name,
                const SizedBox(height: AppSpace.s),
                picker,
              ],
            )
          : Row(
              children: [
                Expanded(child: name),
                const SizedBox(width: AppSpace.s),
                picker,
              ],
            ),
    );
  }
}

/// Need / Want / Savings as three 48dp pills; the picked one wears its bucket colour. Tapping it again clears it
/// to Not sorted. Used by the setup list and the category sheet.
class BucketPicker extends StatelessWidget {
  const BucketPicker({
    super.key,
    required this.name,
    required this.bucket,
    required this.onChanged,
    this.enabled = true,
    this.expand = false,
  });
  final String name;
  final Bucket? bucket;
  final ValueChanged<Bucket?> onChanged;
  final bool enabled;

  /// Fill the width, three equal parts (a form, or large text where three pills side by side would not fit).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    Widget pill(Bucket b) => Semantics(
      button: true,
      selected: bucket == b,
      label: '$name, ${b.label}',
      hint: bucket == b ? 'Double tap to set to not sorted' : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                Haptics.select();
                onChanged(bucket == b ? null : b);
              }
            : null,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          constraints: const BoxConstraints(minHeight: AppSizes.fieldTarget - 4, minWidth: AppSizes.fieldTarget + 8),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s + 2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bucket == b ? bucketColor(b).withValues(alpha: 0.22) : null,
            border: bucket == b ? Border.all(color: bucketColor(b), width: 1.5) : null,
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              b.label,
              style: t.labelMedium?.copyWith(
                color: bucket == b ? c.ink : c.ink2,
                fontWeight: bucket == b ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: c.card2, borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [for (final b in Bucket.values) expand ? Expanded(child: pill(b)) : pill(b)],
      ),
    );
  }
}
