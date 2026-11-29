import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/tax_api.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/tax.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'deductible_sheet.dart';
import 'month_strip.dart';

/// A slab's content is not stretched by the slab, so rows that should span the card are given the full width here.
Widget _fill(Widget child) => SizedBox(width: double.infinity, child: child);

String _money(int paise, bool hidden) => hidden ? '••••' : formatRupees(paise);

/// What the year says in a sentence for the hero: saved or overspent, and how much.
String taxHeadline(TaxSummary s) => s.saved >= 0 ? 'Saved in ${s.label}' : 'Overspent in ${s.label}';

/// Plan > Tax year: the financial year (April to March) as one page an accountant would ask for. How much was saved,
/// how much of the spending is deductible and by which category, what came in, month by month, and a CSV to share.
/// Which categories count as deductible is set here too.
class TaxScreen extends ConsumerStatefulWidget {
  const TaxScreen({super.key, this.now});

  /// Today, for tests (decides which months have not started).
  final DateTime? now;

  @override
  ConsumerState<TaxScreen> createState() => _TaxScreenState();
}

class _TaxScreenState extends ConsumerState<TaxScreen> {
  /// The years the server listed last time, so the chips stay while another year loads.
  List<int> _years = const [];

  @override
  void initState() {
    super.initState();
    // A year the Plan tile already holds may be old (nothing refreshes it while this screen is closed): load it again.
    // Looked at now, before this screen's own first build creates the provider.
    final held = ref.exists(taxSummaryProvider(null));
    // Providers do not change mid-build, so both happen right after this frame's build.
    Future.microtask(() {
      if (!mounted) return;
      if (held) ref.invalidate(taxSummaryProvider(null));
      // From now on the Plan tile shows this year's figure.
      ref.read(taxOpenedProvider.notifier).open();
    });
  }

  @override
  Widget build(BuildContext context) {
    final year = ref.watch(taxYearProvider);
    final async = ref.watch(taxSummaryProvider(year));
    final hidden = ref.watch(balanceHiddenProvider);
    final summary = async.hasValue ? async.value : null;
    if (summary != null) _years = summary.availableYears;

    return DetailScaffold(
      title: 'Tax year',
      onRefresh: () async {
        ref.invalidate(taxSummaryProvider);
        await ref.read(taxSummaryProvider(year).future).then<void>((_) {}).catchError((_) {});
      },
      children: [
        if (summary != null || _years.isNotEmpty) ...[
          _YearRow(
            years: {..._years, ?summary?.fy}.toList()..sort((a, b) => b.compareTo(a)),
            selected: summary?.fy ?? year,
            onPick: (fy) => ref.read(taxYearProvider.notifier).pick(fy),
          ),
          const SizedBox(height: AppSpace.m),
        ],
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.base),
          switchInCurve: Motion.out,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [
              ...previous.map((w) => Positioned(left: 0, right: 0, top: 0, child: w)),
              ?current,
            ],
          ),
          child: KeyedSubtree(
            key: ValueKey((year, summary != null, async.hasError)),
            child: summary != null
                ? (summary.isEmpty
                      ? _Empty(summary: summary)
                      : _Body(summary: summary, hidden: hidden, now: widget.now, year: year))
                : async.hasError
                ? _failed(ref, async.error!, year)
                : const _Loading(),
          ),
        ),
      ],
    );
  }

  Widget _failed(WidgetRef ref, Object error, int? year) {
    if (taxUnsupported(error)) {
      return const EmptyState(
        icon: Icons.system_update_alt_rounded,
        title: 'Update the server',
        message: 'This server is too old to show the tax year here.',
      );
    }
    return ErrorState(message: taxErrorMessage(error), onRetry: () => ref.invalidate(taxSummaryProvider));
  }
}

/// The financial years to pick from, newest first, as pills in a row that scrolls.
class _YearRow extends StatelessWidget {
  const _YearRow({required this.years, required this.selected, required this.onPick});
  final List<int> years;
  final int? selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    // A pill is one line of text plus padding: it grows with the text size, so 200% text is not clipped.
    final height = math.max(48.0, MediaQuery.textScalerOf(context).scale(14) * 1.4 + AppSpace.s * 2 + 8);
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
        itemCount: years.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpace.s),
        itemBuilder: (_, i) {
          final fy = years[i];
          final on = fy == selected;
          return Semantics(
            button: true,
            selected: on,
            label: 'Financial year ${fyLabel(fy)}',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (on) return;
                Haptics.select();
                onPick(fy);
              },
              child: Center(
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.fast),
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.m + 2, vertical: AppSpace.s),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? c.ink : c.card2,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(
                    fyLabel(fy),
                    style: t.labelLarge?.copyWith(color: on ? c.bg : c.ink2, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Skeleton(height: 190, radius: AppRadii.xl),
      SizedBox(height: AppSpace.l),
      Skeleton(height: 190, radius: AppRadii.lg),
      SizedBox(height: AppSpace.l),
      Skeleton(height: 290, radius: AppRadii.lg),
    ],
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.summary});
  final TaxSummary summary;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: LucideIcons.fileText,
    title: 'Nothing counted in ${summary.label}',
    message: 'Income and spending you record between April and March show up here.',
  );
}

class _Body extends ConsumerWidget {
  const _Body({required this.summary, required this.hidden, required this.year, this.now});
  final TaxSummary summary;
  final bool hidden;
  final DateTime? now;

  /// The key the screen loaded this summary with (null is the current year); the sheet reads the same one.
  final int? year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    Widget header(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.xs, AppSpace.l, AppSpace.xs, AppSpace.s),
      child: Semantics(
        header: true,
        child: Text(title, style: t.titleMedium?.copyWith(color: c.ink2)),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        staggered(0, _Hero(summary: summary, hidden: hidden)),
        const SizedBox(height: AppSpace.m),
        staggered(1, _DeductibleCard(summary: summary, hidden: hidden, year: year)),
        header('Month by month'),
        staggered(
          2,
          Slab(
            padding: const EdgeInsets.all(AppSpace.gutter),
            child: _fill(
              TaxMonthStrip(
                months: summary.byMonth,
                hidden: hidden,
                now: summary.wallNow(now ?? DateTime.now()),
                summary: taxStripSummary(summary, hidden: hidden),
              ),
            ),
          ),
        ),
        header('Deductible by category'),
        staggered(
          3,
          _CategoryCard(
            rows: summary.deductibleByCategory,
            total: summary.deductible,
            hidden: hidden,
            empty: 'Nothing is marked deductible in ${summary.label}. Choose which categories count above.',
          ),
        ),
        header('Income by category'),
        staggered(
          4,
          _CategoryCard(
            rows: summary.incomeByCategory,
            total: summary.income,
            hidden: hidden,
            empty: 'No income was recorded in ${summary.label}.',
          ),
        ),
        const SizedBox(height: AppSpace.l),
        staggered(5, _ShareButton(fy: summary.fy)),
        const SizedBox(height: AppSpace.m),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          child: Text(
            'Transfers between your own accounts are not counted. Refunds come off what you spent, in the year they '
            'arrived. The year runs 1 April to 31 March in your time zone.',
            style: t.bodySmall,
          ),
        ),
        const SizedBox(height: AppSpace.l),
      ],
    );
  }
}

/// The loud thing: what was saved over the year, with income and spending beside it.
class _Hero extends StatelessWidget {
  const _Hero({required this.summary, required this.hidden});
  final TaxSummary summary;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final s = summary;
    Widget stat(String label, int paise, Color? color) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.bodySmall),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(_money(paise, hidden), style: moneyStyle(context, size: 20, color: color)),
        ),
      ],
    );
    final stats = [stat('Came in', s.income, c.income), stat('Spent', s.expense, null)];
    return Slab(
      tint: s.saved >= 0 ? c.income : c.expense,
      radius: AppRadii.xl,
      padding: const EdgeInsets.all(AppSpace.l - 4),
      child: _fill(
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(taxHeadline(s), style: t.bodyMedium),
              const SizedBox(height: AppSpace.xs),
              HeroFigure(
                text: _money(s.saved, hidden),
                paise: hidden ? null : s.saved,
                format: formatRupees,
                style: displayMoney(context, size: 40, color: s.saved < 0 ? c.expense : c.ink),
              ),
              const SizedBox(height: AppSpace.s),
              Text('${s.count} ${s.count == 1 ? 'transaction' : 'transactions'} counted', style: t.bodySmall),
              const SizedBox(height: AppSpace.m),
              large
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [stats[0], const SizedBox(height: AppSpace.m), stats[1]],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: stats[0]), const SizedBox(width: AppSpace.m), Expanded(child: stats[1])],
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What can be claimed: the deductible total, how much of the spending it is, and the way to change what counts.
class _DeductibleCard extends StatelessWidget {
  const _DeductibleCard({required this.summary, required this.hidden, required this.year});
  final TaxSummary summary;
  final bool hidden;
  final int? year;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final s = summary;
    final pct = (s.deductibleShare * 100).round();
    final line = s.expense <= 0
        ? 'Nothing spent yet'
        : (s.deductible == 0 ? 'Nothing marked deductible yet' : '$pct% of what you spent');
    final n = s.deductibleCategories.length;
    return Slab(
      padding: EdgeInsets.zero,
      child: _fill(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpace.gutter),
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Deductible', style: t.bodyMedium),
                    const SizedBox(height: AppSpace.xs),
                    HeroFigure(
                      text: _money(s.deductible, hidden),
                      paise: hidden ? null : s.deductible,
                      format: formatRupees,
                      style: displayMoney(context, size: 32),
                    ),
                    const SizedBox(height: AppSpace.m),
                    GlowBar(
                      value: s.deductibleShare,
                      color: taxDeductibleColor,
                      semanticLabel: line,
                    ),
                    const SizedBox(height: AppSpace.s),
                    Text(line, style: t.bodySmall),
                  ],
                ),
              ),
            ),
            Divider(height: 1, thickness: 0.5, color: c.line),
            ListRow(
              title: 'What counts as deductible',
              subtitle: n == 0 ? 'No categories yet' : '$n ${n == 1 ? 'category' : 'categories'} switched on',
              chevron: true,
              onTap: () {
                Haptics.select();
                showDeductibleSheet(context, fy: year);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// The biggest categories with their share, the first few and the rest on request.
class _CategoryCard extends StatefulWidget {
  const _CategoryCard({required this.rows, required this.total, required this.hidden, required this.empty});
  final List<TaxCategoryTotal> rows;
  final int total;
  final bool hidden;
  final String empty;

  @override
  State<_CategoryCard> createState() => _CategoryCardState();
}

class _CategoryCardState extends State<_CategoryCard> {
  static const _first = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final rows = [...widget.rows]..sort((a, b) => b.total.compareTo(a.total));
    if (rows.isEmpty) {
      return Slab(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: _fill(Text(widget.empty, style: t.bodyMedium)),
      );
    }
    final shown = _all ? rows : rows.take(_first).toList();
    final more = rows.length - shown.length;
    return Slab(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.xs),
      child: _fill(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final r in shown) _CategoryRow(row: r, total: widget.total, hidden: widget.hidden),
            if (rows.length > _first)
              TextButton(
                onPressed: () {
                  Haptics.select();
                  setState(() => _all = !_all);
                },
                child: Text(_all ? 'Show fewer' : 'Show $more more'),
              ),
          ],
        ),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.row, required this.total, required this.hidden});
  final TaxCategoryTotal row;
  final int total;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final share = total <= 0 ? 0.0 : row.total * 100 / total;
    final pct = share > 0 && share < 1 ? '<1%' : '${share.round()}%';
    final amount = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerEnd,
      child: Text(
        _money(row.total, hidden),
        textAlign: TextAlign.end,
        style: moneyStyle(context, size: 15, weight: FontWeight.w600),
      ),
    );
    final label = Text(
      categoryLabel(row.category),
      style: t.titleSmall,
      maxLines: large ? 2 : 1,
      overflow: TextOverflow.ellipsis,
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s),
        // At large text the amount drops under the name, so the name keeps the whole line.
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CategoryTile(category: row.category, size: AppSizes.tileSm),
                      const SizedBox(width: AppSpace.m),
                      Expanded(child: label),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: AppSizes.tileSm + AppSpace.m, top: 2),
                    child: Row(
                      children: [
                        Flexible(child: amount),
                        const SizedBox(width: AppSpace.s),
                        Text(pct, style: t.bodySmall),
                      ],
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  CategoryTile(category: row.category, size: AppSizes.tileSm),
                  const SizedBox(width: AppSpace.m),
                  Expanded(child: label),
                  const SizedBox(width: AppSpace.m),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [amount, Text(pct, style: t.bodySmall)],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Downloads the year as CSV and offers it to the share sheet.
class _ShareButton extends ConsumerWidget {
  const _ShareButton({required this.fy});
  final int fy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(taxShareProvider);
    final error = s.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null) ...[
          InlineMessage(warn: true, message: taxErrorMessage(error)),
          const SizedBox(height: AppSpace.m),
        ],
        ProgressButton(
          label: 'Share summary',
          phase: s.phase == TaxSharePhase.busy ? SavePhase.busy : SavePhase.idle,
          onPressed: () {
            Haptics.select();
            ref.read(taxShareProvider.notifier).share(fy);
          },
        ),
      ],
    );
  }
}
