import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/home.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/spend_limit.dart';
import '../../core/streak.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import 'streak_widgets.dart';

/// Opens the spend limit editor. [suggestions] are category names to offer as
/// "doesn't count" chips (this month's categories).
Future<bool?> showSpendLimitSheet(
  BuildContext context, {
  SpendLimit? current,
  List<String> suggestions = const [],
}) {
  return showAppSheet<bool>(
    context,
    guardDiscard: true,
    builder: (_) => SpendLimitSheet(current: current, suggestions: suggestions),
  );
}

class SpendLimitSheet extends ConsumerStatefulWidget {
  const SpendLimitSheet({super.key, this.current, this.suggestions = const []});
  final SpendLimit? current;
  final List<String> suggestions;

  @override
  ConsumerState<SpendLimitSheet> createState() => _SpendLimitSheetState();
}

class _SpendLimitSheetState extends ConsumerState<SpendLimitSheet> {
  // Amounts are typed on the keypad, so they are plain strings ("1250.5").
  late String _daily;
  late String _weekly;
  bool _perDay = true;
  late final TextEditingController _extra;
  late final Set<String> _excluded;
  late bool _rollover;
  // When the limit comes back on (local midnight), or null for not paused.
  DateTime? _pauseUntil;
  bool _busy = false;
  String? _error;
  // One key per distinct request, so a retry after a dropped connection applies once.
  final Map<String, String> _keys = {};

  SpendLimit? get cur => widget.current;

  /// The pause the server already has, if it is still running.
  DateTime? get _pausedBefore => cur?.paused == true ? cur!.pausedUntil : null;

  @override
  void initState() {
    super.initState();
    _daily = cur?.dailyAmount == null ? '' : paiseToInput(cur!.dailyAmount!);
    _weekly = cur?.weeklyAmount == null ? '' : paiseToInput(cur!.weeklyAmount!);
    // Lead with the window the card shows; a limit that only has a week opens on it.
    _perDay = cur?.dailyAmount != null || cur?.weeklyAmount == null;
    _extra = TextEditingController();
    _excluded = {...?cur?.excludeCategories};
    _rollover = cur?.rollover ?? false;
    _pauseUntil = _pausedBefore;
  }

  @override
  void dispose() {
    _extra.dispose();
    super.dispose();
  }

  /// Empty means no limit (null). A trailing "." is just a key waiting for
  /// its decimals.
  ({bool ok, int? paise}) _amount(String text) {
    final t = text.endsWith('.') ? text.substring(0, text.length - 1) : text;
    if (t.isEmpty) return (ok: true, paise: null);
    final p = parseRupeesToPaise(t);
    return (ok: p != null, paise: p);
  }

  String get _typed => _perDay ? _daily : _weekly;
  set _typed(String v) => _perDay ? _daily = v : _weekly = v;

  void _key(String k) {
    final next = applyKeypad(_typed, k);
    if (next != _typed) setState(() => _typed = next);
  }

  Map<String, Object?> _changes() {
    final out = <String, Object?>{};
    final d = _amount(_daily).paise;
    final w = _amount(_weekly).paise;
    if (d != cur?.dailyAmount) out['dailyAmount'] = d;
    if (w != cur?.weeklyAmount) out['weeklyAmount'] = w;
    final before = {...?cur?.excludeCategories};
    if (before.length != _excluded.length || !before.containsAll(_excluded)) {
      out['excludeCategories'] = _excluded.toList()..sort();
    }
    if (_rollover != (cur?.rollover ?? false)) out['rollover'] = _rollover;
    if (_pauseUntil?.millisecondsSinceEpoch !=
        _pausedBefore?.millisecondsSinceEpoch) {
      // null resumes the limit now.
      out['pausedUntil'] = _pauseUntil?.toUtc().toIso8601String();
    }
    return out;
  }

  bool get _valid => _amount(_daily).ok && _amount(_weekly).ok;

  /// The limit comes back at the start of the day after the last paused day.
  static DateTime _backOn(DateTime lastPausedDay) =>
      DateTime(lastPausedDay.year, lastPausedDay.month, lastPausedDay.day + 1);

  void _pauseFor(int days) {
    final now = DateTime.now();
    final until = _backOn(DateTime(now.year, now.month, now.day + days - 1));
    Haptics.select();
    setState(() => _pauseUntil = _pauseUntil == until ? null : until);
  }

  Future<void> _pickPauseDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      helpText: 'Pause until the end of',
      initialDate: _pauseUntil == null
          ? today.add(const Duration(days: 1))
          : _pauseUntil!.subtract(const Duration(days: 1)),
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (picked == null || !mounted) {
      return;
    }
    Haptics.select();
    setState(() => _pauseUntil = _backOn(picked));
  }

  void _addExtra() {
    final v = _extra.text.trim();
    if (v.isEmpty) return;
    setState(() {
      _excluded.add(v.toLowerCase());
      _extra.clear();
    });
  }

  Future<void> _save() async {
    final changes = _changes();
    if (changes.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final key = _keys.putIfAbsent(changes.toString(), newIdempotencyKey);
      await ref
          .read(reviewApiProvider)
          .saveSpendLimit(changes, idempotencyKey: key);
      Haptics.success();
      await ref.read(homeProvider.notifier).refresh();
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final names = {
      ...widget.suggestions.map((e) => e.toLowerCase()),
      ..._excluded,
    }.toList()..sort();
    final streak = ref.watch(streakProvider).value;

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.gutter,
        0,
        AppSpace.gutter,
        AppSpace.l,
      ),
      children: [
        Entrance(
          child: SegmentedPills<bool>(
            values: const [true, false],
            labelOf: (day) => day ? 'Per day' : 'Per week',
            selected: _perDay,
            onChanged: _busy ? (_) {} : (v) => setState(() => _perDay = v),
          ),
        ),
        const SizedBox(height: AppSpace.l),
        Entrance(
          index: 1,
          child: _AmountDisplay(
            text: _typed,
            window: _perDay ? 'a day' : 'a week',
            onClear: _busy || _typed.isEmpty
                ? null
                : () => setState(() => _typed = ''),
          ),
        ),
        const SizedBox(height: AppSpace.m),
        Entrance(
          index: 2,
          child: AmountKeypad(onKey: _key, enabled: !_busy),
        ),
        const SizedBox(height: AppSpace.m),
        Text(
          'A soft limit: it warns you, it never blocks a payment. Clear the amount for no limit. Changes apply from today; earlier days keep the limit they had.',
          style: t.bodySmall?.copyWith(color: c.ink2),
        ),
        Entrance(
          index: 3,
          child: _PauseSection(
            until: _pauseUntil,
            busy: _busy,
            onDays: _pauseFor,
            onPick: _pickPauseDate,
            onResume: () {
              Haptics.select();
              setState(() => _pauseUntil = null);
            },
          ),
        ),
        Entrance(
          index: 4,
          child: GroupedSection(
            header: "Doesn't count",
            footer: 'Rent, EMIs and recurring bills are already left out. Pick anything else to skip.',
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpace.gutter),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: AppSpace.s,
                    runSpacing: AppSpace.s,
                    children: [
                      for (final n in names)
                        FilterChip(
                          label: Text(n),
                          selected: _excluded.contains(n),
                          onSelected: _busy
                              ? null
                              : (v) {
                                  Haptics.select();
                                  setState(() {
                                    v ? _excluded.add(n) : _excluded.remove(n);
                                  });
                                },
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.gutter,
                ),
                child: TextField(
                  controller: _extra,
                  enabled: !_busy,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addExtra(),
                  decoration: InputDecoration(
                    hintText: 'Add another category',
                    filled: false,
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    suffixIcon: IconButton(
                      tooltip: 'Add category',
                      icon: const Icon(Icons.add_circle_outline_rounded),
                      onPressed: _busy ? null : _addExtra,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.m),
        Entrance(
          index: 5,
          child: GroupedSection(
            children: [
              ListRow(
                leading: const RowIcon(
                  Icons.sync_rounded,
                  color: RowColors.indigo,
                ),
                title: 'Carry over yesterday',
                subtitle: 'Leftover or overspend rolls over',
                trailing: Switch(
                  value: _rollover,
                  onChanged: _busy
                      ? null
                      : (v) {
                          Haptics.select();
                          setState(() => _rollover = v);
                        },
                ),
              ),
            ],
          ),
        ),
        if (streak != null) ...[
          const SizedBox(height: AppSpace.m),
          Entrance(
            index: 6,
            child: GroupedSection(
              children: [
                ListRow(
                  leading: RowIcon(
                    Icons.local_fire_department_rounded,
                    color: streakColor(context),
                  ),
                  title: 'Streak',
                  subtitle: streak.current == 0
                      ? 'No streak yet'
                      : '${streak.current} ${streak.unit} in a row, best ${streak.best}',
                  chevron: true,
                  onTap: () => showStreakSheet(context, streak),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    return Column(
      children: [
        SheetHeader(
          title: 'Spend limit',
          leading: SheetAction(
            'Cancel',
            onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          ),
        ),
        Expanded(
          child: PinnedActions(
            inSheet: true,
            body: body,
            actions: [
              if (_error != null)
                InlineMessage(
                  message: _error!,
                  icon: Icons.error_outline,
                  warn: true,
                ),
              FilledButton(
                onPressed: _busy || !_valid ? null : _save,
                child: Text(_busy ? 'Saving' : 'Save'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Digit grouping for what is being typed (lakhs in rupees, thousands elsewhere): see `groupTypedAmount`.
String groupTyped(String typed) => groupTypedAmount(typed);

/// The amount being typed, large and centred, with a quiet "a day" under it
/// and a way to clear it. Empty reads "No limit" in the muted colour. Each
/// key press nudges the figure (Pop) so the keypad feels connected to it.
class _AmountDisplay extends StatelessWidget {
  const _AmountDisplay({
    required this.text,
    required this.window,
    required this.onClear,
  });
  final String text;
  final String window;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final empty = text.isEmpty;
    final shown = empty ? 'No limit' : '${currencySymbol(baseCurrencyCode)}${groupTyped(text)}';
    return MergeSemantics(
      child: Semantics(
        liveRegion: true,
        label: empty
            ? 'No limit $window'
            : 'Limit ${groupTyped(text)} ${baseCurrencyWord()} $window',
        excludeSemantics: true,
        child: Column(
          children: [
            Pop(
              value: text,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  shown,
                  maxLines: 1,
                  style: displayMoney(
                    context,
                    size: empty ? 34 : 52,
                    color: empty ? c.ink3 : c.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              empty ? 'Type an amount to set one' : window,
              style: t.bodyMedium?.copyWith(color: c.ink2),
            ),
            SizedBox(
              height: AppSizes.tapTarget,
              child: Center(
                child: AnimatedOpacity(
                  duration: Motion.of(context, Motion.fast),
                  opacity: onClear == null ? 0 : 1,
                  child: TextButton(
                    onPressed: onClear,
                    child: const Text('Clear limit'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pause the limit for a trip or a festival: 1 day, 3 days, a week or a date.
/// While paused the card shows when the limit comes back, and the streak is
/// held instead of broken.
class _PauseSection extends StatelessWidget {
  const _PauseSection({
    required this.until,
    required this.busy,
    required this.onDays,
    required this.onPick,
    required this.onResume,
  });
  final DateTime? until;
  final bool busy;
  final ValueChanged<int> onDays;
  final VoidCallback onPick;
  final VoidCallback onResume;

  bool _is(int days) {
    if (until == null) {
      return false;
    }
    final now = DateTime.now();
    return until == DateTime(now.year, now.month, now.day + days);
  }

  @override
  Widget build(BuildContext context) {
    final back = until == null ? null : DateFormat('EEE d MMM').format(until!);
    final custom = until != null && !_is(1) && !_is(3) && !_is(7);
    return GroupedSection(
      header: 'Pause',
      footer: 'Going away or celebrating? Pause the limit. Your streak is held, not broken.',
      children: [
        if (back != null)
          ListRow(
            leading: const RowIcon(
              Icons.pause_rounded,
              color: RowColors.graphite,
            ),
            title: 'Paused',
            subtitle: 'Back on $back',
            trailing: TextButton(
              onPressed: busy ? null : onResume,
              child: const Text('Resume'),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(AppSpace.gutter),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: AppSpace.s,
              runSpacing: AppSpace.s,
              children: [
                for (final (days, label) in [
                  (1, '1 day'),
                  (3, '3 days'),
                  (7, '1 week'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _is(days),
                    onSelected: busy ? null : (_) => onDays(days),
                  ),
                ChoiceChip(
                  avatar: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(
                    custom
                        ? 'Until ${DateFormat('d MMM').format(until!.subtract(const Duration(days: 1)))}'
                        : 'Pick a date',
                  ),
                  selected: custom,
                  onSelected: busy ? null : (_) => onPick(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
