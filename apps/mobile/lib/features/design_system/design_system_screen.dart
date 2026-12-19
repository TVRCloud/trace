import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/api/models.dart';
import '../../shared/large_title_scaffold.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/dock/new_entry_button.dart';
import '../../shared/profile_button.dart';
import '../../shared/async_view.dart' show StaleNotice;
import '../../shared/skeleton.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/pills.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/section_widgets.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/tiles.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../home/account_card.dart';
import '../home/spending_card.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

final _light = buildTheme(Brightness.light);
final _dark = buildTheme(Brightness.dark);

/// Living style guide. Every swatch, type sample, spacing bar and component
/// here is read from the same tokens and widgets the app uses, so editing
/// `theme/tokens.dart`, `theme/app_theme.dart` or a shared widget changes
/// this page and the real screens together. Debug builds only (see router).
///
/// To add a component: build it in `lib/shared/`, then add a [_Demo] for it
/// in the matching section below, and a line in `docs/design-system.md`.
class DesignSystemScreen extends StatefulWidget {
  const DesignSystemScreen({super.key});

  @override
  State<DesignSystemScreen> createState() => _DesignSystemScreenState();
}

class _DesignSystemScreenState extends State<DesignSystemScreen> {
  Brightness? _preview; // null: follow the system, like the app does
  String _seg = 'All';

  @override
  Widget build(BuildContext context) {
    final b = _preview ?? MediaQuery.platformBrightnessOf(context);
    return Theme(
      data: b == Brightness.light ? _light : _dark,
      child: Builder(builder: (context) => _page(context, b)),
    );
  }

  Widget _page(BuildContext context, Brightness b) {
    return LargeTitleScaffold(
      title: 'Design system',
      leading: RoundIconButton(icon: LucideIcons.chevronLeft, tooltip: 'Back', onPressed: () => context.pop()),
      children: [
        SegmentedPills<Brightness>(
          values: const [Brightness.light, Brightness.dark],
          selected: b,
          labelOf: (v) => v == Brightness.light ? 'Light' : 'Dark',
          onChanged: (v) => setState(() => _preview = v),
        ),
        SectionHeader('Hero card (solid, no wash)', actionLabel: 'See all', onAction: () {}),
        HeroCard(
          child: Builder(
            builder: (context) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Spent this week', style: Theme.of(context).textTheme.titleSmall?.copyWith(color: context.colors.ink2)),
                const SizedBox(height: AppSpace.s),
                Text('₹4,820', style: moneyFor(context, MoneySize.hero, color: context.colors.ink)),
                const SizedBox(height: AppSpace.l),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.m),
        Row(
          children: [
            const ProfileAvatar(name: 'Asha'),
            const SizedBox(width: AppSpace.m),
            const ProfileAvatar(name: ''),
            const Spacer(),
            const NewEntryButton(),
          ],
        ),
        const SectionHeader('Colour'),
        const _Colours(),
        const SectionHeader('Type'),
        const _TypeScale(),
        const SectionHeader('Space, radius, elevation'),
        const _Layout(),
        const SectionHeader('Wide screens'),
        _wide(),
        const SectionHeader('Controls'),
        _controls(context),
        const SectionHeader('Rows'),
        _rows(),
        const SectionHeader('Money and tiles'),
        _money(context),
        const SectionHeader('Feedback'),
        _feedback(),
        const SectionHeader('Cards'),
        _cards(),
        const SectionHeader('Motion'),
        const _MotionTokens(),
      ],
    );
  }

  Widget _controls(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(onPressed: () {}, child: const Text('Primary')),
        const SizedBox(height: AppSpace.s),
        const FilledButton(onPressed: null, child: Text('Primary, disabled')),
        const SizedBox(height: AppSpace.s),
        OutlinedButton(onPressed: () {}, child: const Text('Secondary')),
        const SizedBox(height: AppSpace.s),
        TextButton(onPressed: () {}, child: const Text('Text button')),
        const SizedBox(height: AppSpace.m),
        Row(
          children: [
            RoundIconButton(icon: LucideIcons.settings, tooltip: 'Round icon button', onPressed: () {}),
            const SizedBox(width: AppSpace.m),
            RoundIconButton(icon: LucideIcons.bell, tooltip: 'With badge', onPressed: () {}, badge: true),
            const Spacer(),
            Switch(value: true, onChanged: (_) {}),
            Switch(value: false, onChanged: (_) {}),
          ],
        ),
        const SizedBox(height: AppSpace.m),
        const TextField(decoration: InputDecoration(labelText: 'Text field')),
        const SizedBox(height: AppSpace.m),
        SegmentedPills<String>(
          values: const ['All', 'Income', 'Spent'],
          selected: _seg,
          labelOf: (v) => v,
          countOf: (v) => v == 'Spent' ? 3 : 0,
          onChanged: (v) => setState(() => _seg = v),
        ),
        const SizedBox(height: AppSpace.m),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AccountPill(label: 'All accounts', onTap: () {}),
        ),
      ],
    );
  }

  /// The window width classes and what each does (`AppBreakpoints`, `AppLayout`, `WindowClass`).
  Widget _wide() {
    return const GroupedSection(
      header: 'Window width classes',
      footer: 'Layout follows the width of the window, not the device: a phone on its side, an iPad in split view and a tablet in portrait land in the class their width says.',
      children: [
        ListRow(title: 'Compact · under 600', value: 'Floating tab bar'),
        ListRow(title: 'Medium · 600 to 840', value: 'Side rail, column 640'),
        ListRow(title: 'Expanded · 840 and up', value: 'Side rail, column 720'),
        ListRow(title: 'Form sheet', value: 'Up to 560 wide'),
      ],
    );
  }

  Widget _rows() {
    return GroupedSection(
      header: 'Grouped section',
      footer: 'Footer text explains the group above it.',
      children: [
        const ListRow(leading: RowIcon(LucideIcons.messageSquare), title: 'Title only (neutral token)'),
        ListRow(
          leading: const RowIcon(LucideIcons.landmark),
          title: 'Value and chevron',
          value: '3',
          chevron: true,
          onTap: () {},
        ),
        const ListRow(
          leading: RowIcon.tinted(LucideIcons.circleAlert, color: RowColors.amber),
          title: 'Warning (meaningful colour)',
          subtitle: 'Needs attention',
          warn: true,
        ),
        ListRow(title: 'Destructive', destructive: true, onTap: () {}),
      ],
    );
  }

  Widget _money(BuildContext context) {
    const cats = ['food', 'groceries', 'shopping', 'transport', 'travel', 'bills', 'rent', 'health', 'salary', 'unknown'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Amounts shrink instead of overflowing at large text sizes.
            const Wrap(
              spacing: AppSpace.l,
              children: [
                AmountText(paise: 25000, isCredit: false, money: MoneySize.large),
                AmountText(paise: 1250000, isCredit: true, money: MoneySize.large),
              ],
            ),
            const SizedBox(height: AppSpace.m),
            Wrap(
              spacing: AppSpace.m,
              runSpacing: AppSpace.m,
              children: [
                for (final c in cats) CategoryTile(category: c, size: AppSizes.tile),
                const InitialsAvatar(name: 'Amegh Ts'),
                const InitialsAvatar(name: 'Sam'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _feedback() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const InlineMessage(message: 'Neutral message with an icon.'),
        const SizedBox(height: AppSpace.s),
        const InlineMessage(message: 'Warning message, always icon plus text.', warn: true, icon: LucideIcons.triangleAlert),
        const SizedBox(height: AppSpace.m),
        const Wrap(
          spacing: AppSpace.s,
          runSpacing: AppSpace.s,
          children: [
            StatusPill(icon: LucideIcons.check, label: 'Good', tone: PillTone.good),
            StatusPill(icon: LucideIcons.circleAlert, label: 'Bad', tone: PillTone.bad),
            StatusPill(icon: LucideIcons.clock, label: 'Warn', tone: PillTone.warn),
            StatusPill(icon: LucideIcons.circle, label: 'Neutral'),
          ],
        ),
        const SizedBox(height: AppSpace.m),
        const Card(child: EmptyState(icon: LucideIcons.inbox, title: 'Empty state', message: 'What goes here and why.')),
        const SizedBox(height: AppSpace.m),
        ErrorState(error: const ApiException(code: 'NETWORK', message: ''), subject: 'your accounts', onRetry: () {}),
        const SizedBox(height: AppSpace.m),
        ErrorState(
          error: const ApiException(code: 'INTERNAL_ERROR', message: '', status: 500, requestId: '8f3a2c1d'),
          onRetry: () {},
        ),
        const SizedBox(height: AppSpace.m),
        InlineError(error: const ApiException(code: 'NETWORK', message: ''), subject: 'your budgets', onRetry: () {}),
        const SizedBox(height: AppSpace.m),
        StaleNotice(error: const ApiException(code: 'NETWORK', message: ''), onRetry: () {}),
        const SizedBox(height: AppSpace.m),
        const SkeletonRegion(
          label: 'Loading example',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SkeletonHero(height: 160, ring: true),
              SizedBox(height: AppSpace.m),
              SkeletonListRow(count: 2),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cards() {
    const accounts = [
      Account(
        id: '1',
        name: 'Travel card',
        type: 'credit_card',
        balance: -450000,
        card: CardDetails(network: 'visa', lastFour: '4821', nameOnCard: 'A. KUMAR'),
      ),
      Account(
        id: '2',
        name: 'Rewards card',
        type: 'credit_card',
        balance: -120000,
        card: CardDetails(network: 'mastercard', lastFour: '9034'),
      ),
      Account(id: '3', name: 'HDFC Bank', type: 'bank', balance: 12345600, matchDigits: ['1234']),
      Account(id: '4', name: 'Savings', type: 'savings', balance: 8450000),
      Account(id: '5', name: 'Cash', type: 'cash', balance: 250000),
      Account(id: '6', name: 'Wallet', type: 'wallet', balance: 82000),
      Account(id: '7', name: 'Stocks', type: 'investment', balance: 5600000),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: AccountCard.heightOf(context) + AppSpace.m,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: accounts.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpace.m),
            itemBuilder: (_, i) => AccountCard(account: accounts[i], hidden: false),
          ),
        ),
        const SizedBox(height: AppSpace.m),
        const SpendingCard(
          byCategory: [(category: 'food', total: 820000), (category: 'transport', total: 430000), (category: 'bills', total: 210000)],
          hidden: false,
        ),
      ],
    );
  }
}

/// One name-and-value line under a token group.
class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: Theme.of(context).textTheme.bodySmall);
}

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

class _Colours extends StatelessWidget {
  const _Colours();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final roles = <(String, Color)>[
      ('bg', c.bg),
      ('card', c.card),
      ('card2', c.card2),
      ('ink', c.ink),
      ('ink2', c.ink2),
      ('ink3', c.ink3),
      ('line2', c.line2),
      ('primary', c.primary),
      ('link', c.link),
      ('toast', c.toast),
      ('toast action', c.toastAction),
      ('income', c.income),
      ('expense', c.expense),
      ('amber', c.amber),
      ('amber text', c.amberText),
      ('warning', c.warningSurface),
    ];
    final rows = <(String, Color)>[
      ('green', RowColors.green),
      ('amber', RowColors.amber),
      ('blue', RowColors.blue),
      ('indigo', RowColors.indigo),
      ('teal', RowColors.teal),
      ('red', RowColors.red),
      ('purple', RowColors.purple),
      ('pink', RowColors.pink),
      ('yellow', RowColors.yellow),
      ('graphite', RowColors.graphite),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Group('Roles (AppColors, change with theme)', roles),
        const SizedBox(height: AppSpace.m),
        _Group('Row and category colours (RowColors)', rows),
        const SizedBox(height: AppSpace.m),
        const _Label('Brand gradient (AppColors.brand)'),
        const SizedBox(height: AppSpace.xs),
        Container(
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.md),
            gradient: LinearGradient(colors: c.brand),
          ),
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.swatches);
  final String title;
  final List<(String, Color)> swatches;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(title),
        const SizedBox(height: AppSpace.s),
        Wrap(
          spacing: AppSpace.m,
          runSpacing: AppSpace.m,
          children: [
            for (final (name, color) in swatches)
              SizedBox(
                width: 72,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: c.line2),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(name, style: Theme.of(context).textTheme.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(_hex(color), style: Theme.of(context).textTheme.labelSmall),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _TypeScale extends StatelessWidget {
  const _TypeScale();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final styles = <(String, TextStyle?)>[
      ('displaySmall', t.displaySmall),
      ('headlineSmall', t.headlineSmall),
      ('titleLarge', t.titleLarge),
      ('titleMedium', t.titleMedium),
      ('titleSmall', t.titleSmall),
      ('bodyLarge', t.bodyLarge),
      ('bodyMedium', t.bodyMedium),
      ('bodySmall', t.bodySmall),
      ('labelLarge', t.labelLarge),
      ('labelMedium', t.labelMedium),
      ('labelSmall', t.labelSmall),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (name, style) in styles)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                child: Text(
                  '$name · ${style?.fontSize?.round()} · w${style?.fontWeight?.value}',
                  style: style,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const SizedBox(height: AppSpace.s),
            Text('Money sizes (tabular figures)', style: t.labelMedium),
            for (final m in MoneySize.values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('₹1,24,560 · ${m.name} ${m.size.round()}', style: moneyFor(context, m)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Layout extends StatelessWidget {
  const _Layout();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final space = <(String, double)>[
      ('xs', AppSpace.xs),
      ('s', AppSpace.s),
      ('m', AppSpace.m),
      ('gutter', AppSpace.gutter),
      ('l', AppSpace.l),
      ('xl', AppSpace.xl),
    ];
    final radii = <(String, double)>[
      ('sm', AppRadii.sm),
      ('md', AppRadii.md),
      ('row', AppRadii.row),
      ('lg', AppRadii.lg),
      ('xl', AppRadii.xl),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Label('AppSpace (4pt grid)'),
        const SizedBox(height: AppSpace.s),
        for (final (name, v) in space)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xs),
            child: Row(
              children: [
                SizedBox(width: 64, child: Text('$name ${v.round()}', style: Theme.of(context).textTheme.labelMedium)),
                Container(width: v * 4, height: 12, decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(3))),
              ],
            ),
          ),
        const SizedBox(height: AppSpace.m),
        const _Label('AppRadii'),
        const SizedBox(height: AppSpace.s),
        Wrap(
          spacing: AppSpace.m,
          runSpacing: AppSpace.m,
          children: [
            for (final (name, v) in radii)
              Column(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(v), border: Border.all(color: c.ink3)),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text('$name ${v.round()}', style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
          ],
        ),
        const SizedBox(height: AppSpace.m),
        const _Label('AppShadows sm / lg (dark relies on surface tone)'),
        const SizedBox(height: AppSpace.s),
        Row(
          children: [
            for (final (i, s) in [AppShadows.sm(context.brightness), AppShadows.lg(context.brightness)].indexed) ...[
              if (i > 0) const SizedBox(width: AppSpace.l),
              Container(
                width: 96,
                height: 64,
                decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(AppRadii.md), boxShadow: s),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _MotionTokens extends StatelessWidget {
  const _MotionTokens();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Label('Motion.fast 150ms · base 300ms · slow 520ms · open 350ms · close 220ms · enter/exit (M3 emphasized) · settle (no overshoot) · spring (after a flick only)'),
        const SizedBox(height: AppSpace.s),
        Pressable(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.l, vertical: AppSpace.m),
            decoration: BoxDecoration(color: context.colors.card, borderRadius: BorderRadius.circular(AppRadii.row)),
            child: const Text('Press and hold: Pressable scales on touch-down'),
          ),
        ),
      ],
    );
  }
}
