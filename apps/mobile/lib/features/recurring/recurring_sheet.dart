import 'package:flutter/cupertino.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/models.dart';
import '../../core/api/recurring_api.dart';
import '../../core/api/transactions_api.dart' show localDateOf;
import '../../core/api/uuid.dart';
import '../../core/categories.dart';
import '../../core/labels.dart';
import '../../core/money.dart';
import '../../core/offline/pending_writes.dart';
import '../../core/offline/save_runner.dart';
import '../../core/providers.dart' show accountsProvider;
import '../../core/recurring.dart';
import '../../shared/account_picker.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../activity/txn_sheet_parts.dart' show CategoryGrid, KindSwitch;
import 'recurring_row.dart' show seriesName;

/// Opens the sheet to add a series (when [series] is null) or edit one. True when something changed.
Future<bool?> showRecurringSheet(
  BuildContext context, {
  RecurringSeries? series,
}) => showAppSheet<bool>(
  context,
  detents: false,
  builder: (_) => RecurringSheet(series: series),
);

/// What the date picker answers: a day, or "no date" (only offered for the end date).
class DatePicked {
  const DatePicked(this.date);
  final DateTime? date;
}

/// A day picker in a sheet; null when cancelled. [allowClear] adds "No end date".
Future<DatePicked?> pickRecurringDate(
  BuildContext context, {
  required DateTime initial,
  required DateTime min,
  bool allowClear = false,
  String title = 'Date',
}) async {
  var picked = initial.isBefore(min) ? min : initial;
  return showAppSheet<DatePicked>(
    context,
    detents: false,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: title,
          leading: SheetAction(
            'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          trailing: SheetAction(
            'Done',
            strong: true,
            onPressed: () => Navigator.of(ctx).pop(DatePicked(picked)),
          ),
        ),
        SizedBox(
          height: 216,
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.date,
            initialDateTime: initial.isBefore(min) ? min : initial,
            minimumDate: min,
            maximumDate: DateTime(DateTime.now().year + 30),
            onDateTimeChanged: (d) {
              Haptics.select();
              picked = d;
            },
          ),
        ),
        if (allowClear)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.m),
            child: TextButton(
              onPressed: () => Navigator.of(ctx).pop(const DatePicked(null)),
              child: const Text('No end date'),
            ),
          )
        else
          const SizedBox(height: AppSpace.m),
      ],
    ),
  );
}

/// Add or edit a series: Spent, Received or Moved, the amount, account, category (or To account), payee, "Repeats
/// every N units", a start date, an optional end date and whether it adds itself. Editing also offers Pause or
/// Resume and Delete (asks first; no undo). Checks like the web before sending; field problems the server finds
/// show under their field. Needs a connection.
class RecurringSheet extends ConsumerStatefulWidget {
  const RecurringSheet({super.key, this.series});
  final RecurringSeries? series;

  @override
  ConsumerState<RecurringSheet> createState() => _RecurringSheetState();
}

class _RecurringSheetState extends ConsumerState<RecurringSheet> {
  late String _kind = widget.series?.type ?? 'expense';
  String? _accountId;
  String? _toId;
  String? _categoryId;
  late String _unit = widget.series?.unit ?? 'month';
  late DateTime _start = _parse(widget.series?.startDate) ?? _today();
  late DateTime? _end = _parse(widget.series?.endDate);
  late bool _autoPost = widget.series?.autoPost ?? false;
  late final TextEditingController _amount = TextEditingController(
    text: widget.series == null ? '' : paiseToInput(widget.series!.amount),
  );
  late final TextEditingController _payee = TextEditingController(
    text: widget.series?.payee ?? '',
  );
  late final TextEditingController _every = TextEditingController(
    text: '${widget.series?.every ?? 1}',
  );
  SavePhase _phase = SavePhase.idle;
  String? _error;
  Map<String, String> _issues = const {};
  int _shake = 0;

  /// The new series' id, made once per sheet: a retry of the same save returns the same series.
  final String _id = newUuidV7();

  /// Over 3 seconds into a save: "Weak connection, still saving…".
  bool _slow = false;

  /// A save that could not reach the server: "Save when connection is back".
  SaveOffline<Object?>? _offline;

  /// Sends one write through the shared save helper (ticket 56): retries a weak connection with the same id, catches
  /// every error and always resets the button. True when it went through.
  Future<bool> _write(Future<void> Function() call, {bool queueable = false, bool deleting = false}) async {
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
      _issues = const {};
      _offline = null;
      _slow = false;
    });
    var ok = false;
    try {
      final result = await ref.read(saveRunnerProvider).run<Object?>(
        () async {
          await call();
          return null;
        },
        deleting: deleting,
        onSlow: () {
          if (mounted) setState(() => _slow = true);
        },
      );
      if (!mounted) return false;
      switch (result) {
        case Saved<Object?>():
          ok = true;
          return true;
        case SaveOffline<Object?>():
          if (queueable) {
            Haptics.warn();
            setState(() {
              _phase = SavePhase.idle;
              _offline = result;
            });
          } else {
            _fail(message: "Couldn't reach the server. Check your connection and try again.");
          }
        case SaveConflict<Object?>():
          ref.invalidate(recurringProvider);
          _fail(message: 'Changed on another device. Close this and open it again to see the latest values.');
        case SaveFailed<Object?>(:final error):
          _failFrom(error);
      }
      return false;
    } finally {
      if (mounted && !ok) {
        setState(() {
          if (_phase == SavePhase.busy) _phase = SavePhase.idle;
          _slow = false;
        });
      }
    }
  }

  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final amount = parseRupeesToPaise(_amount.text) ?? 0;
    final payee = _payee.text.trim();
    await ref.read(pendingWritesProvider.notifier).add(
      kind: 'recurring',
      label: '${_editing ? 'Changes to repeating' : 'Repeating'} ${formatPaise(amount)}${payee.isEmpty ? '' : ' $payee'}',
      writes: offline.writes,
    );
    if (!mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text("Saved on this phone. It's sent when the connection is back.")));
    Navigator.of(context).pop(false);
  }

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static DateTime? _parse(String? s) {
    final d = s == null ? null : DateTime.tryParse(s);
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  bool get _editing => widget.series != null;
  bool get _busy => _phase != SavePhase.idle;
  bool get _transfer => _kind == 'transfer';
  int? get _everyN => int.tryParse(_every.text);

  @override
  void initState() {
    super.initState();
    final s = widget.series;
    _accountId = s?.accountId;
    _toId = s?.toAccountId;
    _categoryId = s?.categoryId;
  }

  @override
  void dispose() {
    _amount.dispose();
    _payee.dispose();
    _every.dispose();
    super.dispose();
  }

  void _touch(String field) {
    if (_error == null && !_issues.containsKey(field)) return;
    setState(() {
      _error = null;
      _issues = {..._issues}..remove(field);
    });
  }

  /// The same checks the web makes, by field name.
  Map<String, String> _validate() {
    final out = <String, String>{};
    final amount = parseRupeesToPaise(_amount.text);
    if (amount == null || amount <= 0) {
      out['amount'] = 'Enter an amount like 250 or 250.50.';
    }
    if (_accountId == null) out['accountId'] = 'Pick an account.';
    if (_transfer) {
      if (_toId == null) {
        out['toAccountId'] = 'Pick the account the money goes to.';
      } else if (_toId == _accountId) {
        out['toAccountId'] = 'Pick a different account to move money to.';
      }
    } else if (_categoryId == null) {
      out['categoryId'] = 'Pick a category.';
    }
    final n = _everyN;
    if (n == null || n < 1 || n > 365) out['every'] = 'Repeat every 1 to 365.';
    final end = _end;
    if (end != null && end.isBefore(_start)) {
      out['endDate'] = 'The end date is before the start date.';
    }
    return out;
  }

  Map<String, Object?> _changes() {
    final s = widget.series!;
    final out = <String, Object?>{};
    final typeChanged = _kind != s.type;
    if (typeChanged) out['type'] = _kind;
    final amount = parseRupeesToPaise(_amount.text);
    if (amount != s.amount) out['amount'] = amount;
    if (_accountId != s.accountId) out['accountId'] = _accountId;
    if (_transfer) {
      if (typeChanged || _toId != s.toAccountId) out['toAccountId'] = _toId;
      if (typeChanged) out['categoryId'] = null;
    } else {
      if (typeChanged || _categoryId != s.categoryId) {
        out['categoryId'] = _categoryId;
      }
      if (typeChanged) out['toAccountId'] = null;
    }
    final payee = _payee.text.trim();
    if (payee != (s.payee ?? '')) out['payee'] = payee.isEmpty ? null : payee;
    if (_everyN != s.every) out['every'] = _everyN;
    if (_unit != s.unit) out['unit'] = _unit;
    if (localDateOf(_start) != s.startDate) {
      out['startDate'] = localDateOf(_start);
    }
    final end = _end == null ? null : localDateOf(_end!);
    if (end != s.endDate) out['endDate'] = end;
    if (_autoPost != s.autoPost) out['autoPost'] = _autoPost;
    return out;
  }

  void _fail({Map<String, String> issues = const {}, String? message}) {
    Haptics.warn();
    setState(() {
      _phase = SavePhase.idle;
      _issues = issues;
      _error = message;
      _shake++;
    });
  }

  Future<void> _finish() async {
    Haptics.success();
    setState(() => _phase = SavePhase.done);
    await Future<void>.delayed(
      Motion.of(context, const Duration(milliseconds: 420)),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _save() async {
    final problems = _validate();
    if (problems.isNotEmpty) {
      _fail(issues: problems, message: 'Check the highlighted fields.');
      return;
    }
    FocusScope.of(context).unfocus();
    if (_editing) {
      final changes = _changes();
      if (changes.isEmpty) {
        Navigator.of(context).pop(false);
        return;
      }
      final base = widget.series!;
      if (await _write(
        () => ref.read(recurringApiProvider).update(base.id, changes, baseUpdatedAt: base.updatedAt),
        queueable: true,
      )) {
        ref.invalidate(recurringProvider);
        if (mounted) await _finish();
      }
      return;
    }
    final saved = await _write(
      () => ref
          .read(recurringApiProvider)
          .create(
            id: _id,
            type: _kind,
            amount: parseRupeesToPaise(_amount.text)!,
            accountId: _accountId!,
            categoryId: _categoryId,
            toAccountId: _toId,
            payee: _payee.text,
            every: _everyN!,
            unit: _unit,
            startDate: localDateOf(_start),
            endDate: _end == null ? null : localDateOf(_end!),
            autoPost: _autoPost,
          ),
      queueable: true,
    );
    if (!saved) return;
    ref.invalidate(recurringProvider);
    if (mounted) await _finish();
  }

  static const _fields = {
    'amount',
    'accountId',
    'toAccountId',
    'categoryId',
    'every',
    'startDate',
    'endDate',
    'payee',
  };

  void _failFrom(Object e) {
    final issues = fieldIssues(e);
    if (issues.isNotEmpty) {
      final other = [
        for (final en in issues.entries)
          if (!_fields.contains(en.key)) en.value,
      ];
      _fail(
        issues: issues,
        message: other.isEmpty
            ? 'Check the highlighted fields.'
            : other.join(' '),
      );
      return;
    }
    _fail(
      message: e is ApiException
          ? e.plainMessage
          : 'Something went wrong. Try again.',
    );
  }

  Future<void> _togglePause() async {
    final s = widget.series!;
    if (!await _write(() => ref.read(recurringApiProvider).update(s.id, {'paused': !s.paused}))) return;
    ref.invalidate(recurringProvider);
    Haptics.success();
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final s = widget.series!;
    final name = seriesName(
      s,
      ref.read(categoriesProvider).value ?? const <Category>[],
    );
    final ok = await confirmDestructive(
      context,
      title: 'Delete "$name"?',
      body: 'It stops adding entries. What it already added stays. This cannot be undone.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // A repeated delete that finds it already gone counts as done.
    if (!await _write(() => ref.read(recurringApiProvider).delete(s.id), deleting: true)) return;
    ref.invalidate(recurringProvider);
    Haptics.success();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Deleted $name')));
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _pickAccount(List<Account> accounts, {required bool to}) async {
    final choice = await showAccountPicker(
      context,
      accounts: accounts,
      selectedId: to ? _toId : _accountId,
      title: to
          ? 'Move money to'
          : (_transfer ? 'Move money from' : 'Choose account'),
    );
    final id = choice?.id;
    if (id == null || !mounted) return;
    setState(() {
      if (to) {
        _toId = id;
      } else {
        _accountId = id;
      }
    });
    _touch(to ? 'toAccountId' : 'accountId');
  }

  Future<void> _pickStart() async {
    final r = await pickRecurringDate(
      context,
      initial: _start,
      min: DateTime(2000),
      title: 'Starts',
    );
    final d = r?.date;
    if (d == null || !mounted) return;
    setState(() => _start = DateTime(d.year, d.month, d.day));
    _touch('startDate');
    _touch('endDate');
  }

  Future<void> _pickEnd() async {
    final r = await pickRecurringDate(
      context,
      initial: _end ?? _start,
      min: _start,
      allowClear: _end != null,
      title: 'Ends',
    );
    if (r == null || !mounted) return;
    final d = r.date;
    setState(() => _end = d == null ? null : DateTime(d.year, d.month, d.day));
    _touch('endDate');
  }

  void _setKind(String kind) {
    if (kind == _kind) return;
    setState(() {
      // A category of one kind is not one for the other.
      _categoryId = null;
      _kind = kind;
      _error = null;
      _issues = const {};
    });
  }

  Widget _fieldError(String key) {
    final m = _issues[key];
    if (m == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xs,
        AppSpace.xs,
        AppSpace.xs,
        0,
      ),
      child: Semantics(
        liveRegion: true,
        child: Text(
          m,
          key: ValueKey('issue-$key'),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: context.colors.expense),
        ),
      ),
    );
  }

  Widget _categories(AsyncValue<List<Category>> async) {
    return switch (async) {
      AsyncData(:final value) => () {
        final kind = _kind == 'income' ? 'income' : 'expense';
        final options = pickableCategories(value, kind);
        final current = categoryById(value, _categoryId);
        if (current != null && current.isArchived && current.kind == kind) {
          options.add(current);
        }
        if (options.isEmpty) {
          return Text(
            'No categories yet. Add one in Settings.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          );
        }
        return CategoryGrid(
          categories: options,
          selectedId: _categoryId,
          enabled: !_busy,
          onChanged: (cat) {
            setState(() => _categoryId = cat.id);
            _touch('categoryId');
          },
        );
      }(),
      AsyncError() => InlineMessage(
        icon: Icons.cloud_off_outlined,
        message: "Couldn't load categories.",
        action: TextButton(
          onPressed: () => ref.invalidate(categoriesProvider),
          child: const Text('Try again'),
        ),
      ),
      _ => const Skeleton(height: 120),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    if (_accountId == null && accounts.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _accountId == null) {
          setState(() => _accountId = accounts.first.id);
        }
      });
    }
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final toAccount = accounts.where((a) => a.id == _toId).firstOrNull;
    final date = DateFormat('d MMM y');
    final n = _everyN ?? 1;
    final s = widget.series;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing ? 'Edit recurring' : 'New recurring',
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            ),
          ),
          Flexible(
            child: ScrollFade(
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
                    KindSwitch(
                      kind: _kind,
                      enabled: !_busy,
                      onChanged: _setKind,
                    ),
                    const SizedBox(height: AppSpace.m),
                    HeroAmountField(
                      fieldKey: const ValueKey('recurring-amount'),
                      controller: _amount,
                      semanticLabel: 'Amount',
                      enabled: !_busy,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
                      ],
                      onChanged: (_) => _touch('amount'),
                    ),
                    Center(child: _fieldError('amount')),
                    const SizedBox(height: AppSpace.m),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      children: [
                        ListRow(
                          title: _transfer ? 'From account' : 'Account',
                          leading: RowIcon(
                            account == null
                                ? LucideIcons.wallet
                                : accountIcon(account.type),
                            color: RowColors.blue,
                          ),
                          value: account?.name ?? 'Choose',
                          chevron: true,
                          onTap: _busy || accounts.isEmpty
                              ? null
                              : () => _pickAccount(accounts, to: false),
                        ),
                        if (_transfer)
                          ListRow(
                            title: 'To account',
                            leading: RowIcon(
                              toAccount == null
                                  ? LucideIcons.wallet
                                  : accountIcon(toAccount.type),
                              color: RowColors.teal,
                            ),
                            value: toAccount?.name ?? 'Choose',
                            chevron: true,
                            onTap: _busy || accounts.length < 2
                                ? null
                                : () => _pickAccount(accounts, to: true),
                          ),
                      ],
                    ),
                    _fieldError('accountId'),
                    _fieldError('toAccountId'),
                    if (accounts.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpace.xs),
                        child: Text(
                          'Add an account first.',
                          style: t.bodySmall,
                        ),
                      )
                    else if (_transfer && accounts.length < 2)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpace.xs),
                        child: Text(
                          'Moving money needs two accounts. Add another first.',
                          style: t.bodySmall,
                        ),
                      ),
                    if (!_transfer) ...[
                      const SizedBox(height: AppSpace.l),
                      _categories(ref.watch(categoriesProvider)),
                      _fieldError('categoryId'),
                    ],
                    const SizedBox(height: AppSpace.l),
                    TextField(
                      key: const Key('recurringPayee'),
                      controller: _payee,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: _transfer
                            ? 'What is it for? (optional)'
                            : (_kind == 'income'
                                  ? 'From whom? (optional)'
                                  : 'Paid to? (optional)'),
                        prefixIcon: const Icon(LucideIcons.store, size: 18),
                      ),
                    ),
                    _fieldError('payee'),
                    const SizedBox(height: AppSpace.l),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Repeats every',
                            style: t.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.s),
                        SizedBox(
                          width: 76,
                          child: TextField(
                            key: const Key('recurringEvery'),
                            controller: _every,
                            enabled: !_busy,
                            textAlign: TextAlign.center,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            onChanged: (_) {
                              setState(() {});
                              _touch('every');
                            },
                          ),
                        ),
                      ],
                    ),
                    _fieldError('every'),
                    const SizedBox(height: AppSpace.s),
                    SegmentedPills<String>(
                      values: recurringUnits,
                      labelOf: (u) {
                        final word = switch (u) {
                          'day' => 'Day',
                          'week' => 'Week',
                          'month' => 'Month',
                          _ => 'Year',
                        };
                        return n == 1 ? word : '${word}s';
                      },
                      selected: _unit,
                      onChanged: (u) {
                        if (!_busy) setState(() => _unit = u);
                      },
                    ),
                    const SizedBox(height: AppSpace.m),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      children: [
                        ListRow(
                          title: 'Starts',
                          leading: const RowIcon(
                            LucideIcons.calendar,
                            color: RowColors.indigo,
                          ),
                          value: date.format(_start),
                          chevron: true,
                          onTap: _busy ? null : _pickStart,
                        ),
                        ListRow(
                          title: 'Ends',
                          leading: const RowIcon(
                            LucideIcons.calendarX,
                            color: RowColors.graphite,
                          ),
                          value: _end == null ? 'Never' : date.format(_end!),
                          chevron: true,
                          onTap: _busy ? null : _pickEnd,
                        ),
                      ],
                    ),
                    _fieldError('startDate'),
                    _fieldError('endDate'),
                    const SizedBox(height: AppSpace.m),
                    GroupedSection(
                      dividerIndent: AppSpace.gutter,
                      children: [
                        ListRow(
                          title: 'Add it by itself when due',
                          subtitle: _autoPost
                              ? 'Trace adds it on the due date without asking.'
                              : 'Off: it shows as due and waits for you to tap Add.',
                          trailing: Switch(
                            key: const Key('recurringAutoPost'),
                            value: _autoPost,
                            onChanged: _busy
                                ? null
                                : (v) => setState(() => _autoPost = v),
                          ),
                        ),
                      ],
                    ),
                    AnimatedSize(
                      duration: Motion.of(context, Motion.base),
                      curve: Motion.settle,
                      alignment: Alignment.topCenter,
                      child: _error == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.only(top: AppSpace.m),
                              child: Shake(
                                trigger: _shake,
                                child: InlineMessage(
                                  message: _error!,
                                  icon: Icons.error_outline_rounded,
                                  warn: true,
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.gutter,
              AppSpace.s,
              AppSpace.gutter,
              AppSpace.s,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_slow && _busy)
                  const Padding(
                    padding: EdgeInsets.only(bottom: AppSpace.s),
                    child: InlineMessage(message: 'Weak connection, still saving…', icon: Icons.cloud_queue_outlined),
                  ),
                if (_offline != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.s),
                    child: InlineMessage(
                      key: const Key('saveOffline'),
                      icon: Icons.cloud_off_outlined,
                      message: "You're offline. What you typed is still here.",
                      action: TextButton(onPressed: _queue, child: const Text('Save when connection is back')),
                    ),
                  ),
                ProgressButton(
                  label: _offline != null ? 'Try again' : (_editing ? 'Save' : 'Add'),
                  phase: _phase,
                  onPressed: _save,
                ),
                if (_editing && s != null) ...[
                  const SizedBox(height: AppSpace.xs),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      if (s.nextDue != null)
                        TextButton(
                          key: const Key('recurringPause'),
                          onPressed: _busy ? null : _togglePause,
                          child: Text(s.paused ? 'Resume' : 'Pause'),
                        ),
                      TextButton(
                        key: const Key('recurringDelete'),
                        onPressed: _busy ? null : _delete,
                        style: TextButton.styleFrom(foregroundColor: c.expense),
                        child: const Text('Delete'),
                      ),
                    ],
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
