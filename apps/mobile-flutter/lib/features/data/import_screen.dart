import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/data_api.dart';
import '../../core/data.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/premium.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'data_widgets.dart';
import 'mapping_sheet.dart';

String _count(int n) => NumberFormat.decimalPattern().format(n);
String _noun(int n) => n == 1 ? 'transaction' : 'transactions';

/// Settings > Your data > Import: pick a CSV and an account, see what the server makes of it, settle what it asks,
/// then add the rows. Nothing is written until the last button.
class ImportScreen extends ConsumerWidget {
  const ImportScreen({super.key});

  Future<void> _columns(
    BuildContext context,
    WidgetRef ref, {
    List<String>? headers,
    List<String> missing = const [],
  }) async {
    final s = ref.read(importProvider);
    final h = headers ?? s.preview?.headers ?? const <String>[];
    if (h.isEmpty) return;
    final r = await showMappingSheet(
      context,
      headers: h,
      initial: s.mapping ?? s.preview?.mapping ?? const ImportMapping(),
      sign: s.amountSign,
      missing: missing,
    );
    if (r != null) {
      await ref
          .read(importProvider.notifier)
          .setColumns(r.mapping, sign: r.sign);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(importProvider);
    final n = ref.read(importProvider.notifier);

    if (s.commitPhase == CommitPhase.done && s.result != null) {
      return DetailScaffold(
        showAlertsBell: false,
        title: 'Import',
        children: [_Done(result: s.result!)],
      );
    }

    final fileName = s.file?.name;
    final fileRows = s.file?.rows;
    final previewError = s.previewError;
    final mapping = previewError == null ? null : needsMapping(previewError);

    return DetailScaffold(
      showAlertsBell: false,
      title: 'Import',
      children: [
        staggered(
          0,
          const DataHero(
            icon: LucideIcons.fileUp,
            color: RowColors.indigo,
            title: 'Bring in a statement',
            message: 'Pick a CSV from your bank or another app. Up to 1 MB and 500 rows at a time. All rows go into the account you pick, and nothing is saved until you confirm.',
          ),
        ),
        staggered(
          1,
          GroupedSection(
            header: 'File',
            children: [
              ListRow(
                leading: const RowIcon(
                  LucideIcons.fileSpreadsheet,
                  color: RowColors.teal,
                ),
                title: fileName ?? 'Choose a CSV file',
                subtitle: fileName == null
                    ? null
                    : '${_count(fileRows ?? 0)} ${(fileRows ?? 0) == 1 ? 'row' : 'rows'}',
                chevron: true,
                onTap: s.commitPhase == CommitPhase.busy
                    ? null
                    : () {
                        Haptics.select();
                        n.pickFile();
                      },
              ),
            ],
          ),
        ),
        if (s.fileError != null) ...[
          const SizedBox(height: AppSpace.s),
          InlineMessage(
            message: s.fileError!.message,
            icon: Icons.error_outline_rounded,
            warn: true,
          ),
        ],
        staggered(
          2,
          AccountChoice(
            header: 'Add to',
            footer: 'Every row goes into this account, even if the file names several.',
            selected: s.accountId,
            enabled: s.commitPhase != CommitPhase.busy,
            onChanged: (id) {
              if (id != null) n.setAccount(id);
            },
          ),
        ),
        const SizedBox(height: AppSpace.l),
        if (s.file == null || s.accountId == null)
          InlineMessage(
            message: s.file == null
                ? 'Choose a file and the account it belongs to. Then you see what will be added.'
                : 'Choose the account these transactions belong to.',
            icon: Icons.info_outline,
          )
        else
          switch (s.previewPhase) {
            PreviewPhase.idle => SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: s.canPreview ? n.runPreview : null,
                child: const Text('Preview import'),
              ),
            ),
            // Reading again with a preview already on screen (a switch changed): keep it, Add waits.
            PreviewPhase.loading when s.preview != null => _PreviewView(
              onColumns: () => _columns(context, ref),
            ),
            PreviewPhase.loading => const _Reading(),
            PreviewPhase.failed when mapping != null => _NeedsColumns(
              onChoose: () => _columns(
                context,
                ref,
                headers: mapping.headers,
                missing: mapping.missing,
              ),
            ),
            PreviewPhase.failed => Builder(
              builder: (_) {
                // The real error decides: an older server has nothing to retry.
                final error = previewError ?? const ApiException(code: 'UNKNOWN', message: '');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (s.lostHere) ...[
                      _LostAnswer(
                        accountName: s.lostAccountName,
                        onDismiss: n.dismissLostAnswer,
                      ),
                      const SizedBox(height: AppSpace.s),
                    ],
                    DataError(
                      error: error,
                      action: importUnsupported(error)
                          ? null
                          : TextButton(
                              onPressed: n.runPreview,
                              child: const Text('Try again'),
                            ),
                    ),
                  ],
                );
              },
            ),
            PreviewPhase.ready => _PreviewView(
              onColumns: () => _columns(context, ref),
            ),
          },
      ],
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      label: 'Reading your file',
      child: Slab(
        child: Row(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            const SizedBox(width: AppSpace.m),
            Expanded(child: Text('Reading your file', style: t.titleSmall)),
          ],
        ),
      ),
    );
  }
}

class _NeedsColumns extends StatelessWidget {
  const _NeedsColumns({required this.onChoose});
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Slab(
      tint: RowColors.amber,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Match your columns', style: t.titleMedium),
          const SizedBox(height: AppSpace.xs),
          Text(
            'The app could not tell which column is the date and which is the amount. Choose them once.',
            style: t.bodyMedium,
          ),
          const SizedBox(height: AppSpace.m),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onChoose,
              child: const Text('Choose columns'),
            ),
          ),
        ],
      ),
    );
  }
}

String _columnsSummary(ImportMapping m) {
  final parts = [
    if (m.date != null) 'Date',
    if (m.amount != null) 'Amount',
    if (m.debit != null || m.credit != null) 'Money in and out',
    if (m.description != null) 'Description',
    if (m.category != null) 'Category',
  ];
  return parts.isEmpty ? 'Choose' : parts.join(', ');
}

class _PreviewView extends ConsumerStatefulWidget {
  const _PreviewView({required this.onColumns});
  final VoidCallback onColumns;

  @override
  ConsumerState<_PreviewView> createState() => _PreviewViewState();
}

class _PreviewViewState extends ConsumerState<_PreviewView> {
  bool _allProblems = false;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(importProvider);
    final p = s.preview;
    if (p == null) return const SizedBox.shrink();
    final n = ref.read(importProvider.notifier);
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final hidden = ref.watch(balanceHiddenProvider);
    String money(int paise) => hidden ? '••••' : formatRupees(paise);
    final day = DateFormat('d MMM y');

    final commitPhase = switch (s.commitPhase) {
      CommitPhase.idle => SavePhase.idle,
      CommitPhase.busy => SavePhase.busy,
      CommitPhase.done => SavePhase.done,
    };
    final shownProblems = _allProblems ? p.errors : p.errors.take(4).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.previewPhase == PreviewPhase.loading)
          const Padding(
            padding: EdgeInsets.only(bottom: AppSpace.s),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (s.lostHere) ...[
          _LostAnswer(
            accountName: s.lostAccountName,
            onDismiss: n.dismissLostAnswer,
          ),
          const SizedBox(height: AppSpace.s),
        ],
        Slab(
          tint: p.importCount > 0 ? c.income : c.amber,
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.importCount == 1
                      ? 'New transaction to add'
                      : 'New transactions to add',
                  style: t.bodyMedium,
                ),
                const SizedBox(height: AppSpace.xs),
                HeroFigure(
                  text: _count(p.importCount),
                  paise: p.importCount,
                  format: _count,
                  style: displayMoney(context, size: 44),
                ),
                const SizedBox(height: AppSpace.m),
                Wrap(
                  spacing: AppSpace.l,
                  runSpacing: AppSpace.s,
                  children: [
                    _Stat(label: 'In the file', value: _count(p.totalRows)),
                    _Stat(
                      label: 'Already there',
                      value: _count(p.duplicateCount),
                    ),
                    _Stat(
                      label: 'Cannot read',
                      value: _count(p.invalidCount),
                      warn: p.invalidCount > 0,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.m),
                Wrap(
                  spacing: AppSpace.l,
                  runSpacing: AppSpace.s,
                  children: [
                    _Stat(
                      label: 'Money in',
                      value: money(p.incomeTotal),
                      tone: c.income,
                    ),
                    _Stat(
                      label: 'Money out',
                      value: money(p.expenseTotal),
                      tone: c.expense,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        for (final w in p.warnings) ...[
          const SizedBox(height: AppSpace.s),
          InlineMessage(
            message: w,
            warn: true,
            icon: Icons.warning_amber_rounded,
          ),
        ],
        if (p.ambiguousDates) ...[
          GroupedSection(
            header: 'Which way do your dates read?',
            footer: s.dateOrder == null
                ? 'Some dates, like 04/05/2026, could be 4 May or 5 April. Choose one to continue.'
                : null,
            children: [
              for (final (o, title, hint) in [
                (DateOrder.dmy, 'Day first', '31/12/2026 is 31 December'),
                (DateOrder.mdy, 'Month first', '12/31/2026 is 31 December'),
              ])
                ListRow(
                  title: title,
                  subtitle: hint,
                  trailing: s.dateOrder == o
                      ? Icon(Icons.check_rounded, color: c.primary)
                      : null,
                  semanticsLabel: s.dateOrder == o ? '$title, selected' : title,
                  onTap: () {
                    Haptics.select();
                    n.setDateOrder(o);
                  },
                ),
            ],
          ),
        ],
        GroupedSection(
          header: 'How it was read',
          children: [
            ListRow(
              leading: const RowIcon(
                LucideIcons.columns3,
                color: RowColors.indigo,
              ),
              title: 'Columns',
              subtitle: _columnsSummary(s.mapping ?? p.mapping),
              chevron: true,
              onTap: widget.onColumns,
            ),
          ],
        ),
        if (p.sample.isNotEmpty)
          GroupedSection(
            header: 'First rows',
            footer: p.totalRows > p.sample.length
                ? 'Showing ${p.sample.length} of ${_count(p.totalRows)}.'
                : null,
            children: [
              for (final r in p.sample)
                Opacity(
                  opacity: r.duplicate ? 0.55 : 1,
                  child: ListRow(
                    title: r.description.isEmpty
                        ? 'No description'
                        : r.description,
                    subtitle:
                        '${_date(day, r.date)} · ${r.category ?? 'No category'}${r.duplicate ? ' · Already there' : ''}',
                    trailing: Text(
                      '${r.isIncome ? '+' : '-'}${money(r.amount)}',
                      style: moneyStyle(
                        context,
                        size: 15,
                        weight: FontWeight.w600,
                        color: r.isIncome ? c.income : c.ink,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        if (p.errors.isNotEmpty)
          GroupedSection(
            header: 'Cannot read (${_count(p.invalidCount)})',
            footer: 'These rows are left out. Fix them in the file and import again if you need them.',
            children: [
              for (final e in shownProblems)
                ListRow(
                  leading: RowIcon(
                    Icons.priority_high_rounded,
                    color: RowColors.amber,
                  ),
                  title: 'Row ${e.row}',
                  subtitle: _problemText(e, hidden: hidden),
                ),
              if (p.errors.length > 4)
                ListRow(
                  title: _allProblems
                      ? 'Show fewer'
                      : 'Show all ${p.errors.length}',
                  chevron: true,
                  onTap: () => setState(() => _allProblems = !_allProblems),
                ),
            ],
          ),
        GroupedSection(
          header: 'Options',
          children: [
            if (p.duplicateCount > 0)
              ListRow(
                title: 'Add the ones already there',
                semanticsLabel:
                    'Add the ones already there, ${s.includeDuplicates ? 'on' : 'off'}',
                onTap: s.duplicatesLocked
                    ? null
                    : () => n.setIncludeDuplicates(!s.includeDuplicates),
                subtitle: s.duplicatesLocked
                    ? 'Off for now: some rows may already be added'
                    : '${_count(p.duplicateCount)} match something on this account',
                trailing: ExcludeSemantics(
                  child: Switch(
                    value: s.includeDuplicates,
                    onChanged: s.duplicatesLocked
                        ? null
                        : (v) => n.setIncludeDuplicates(v),
                  ),
                ),
              ),
            ListRow(
              title: 'Change the account balance',
              semanticsLabel:
                  'Change the account balance, ${s.adjustBalance ? 'on' : 'off'}',
              onTap: () => n.setAdjustBalance(!s.adjustBalance),
              subtitle: 'Leave off if already counted',
              trailing: ExcludeSemantics(
                child: Switch(
                  value: s.adjustBalance,
                  onChanged: (v) => n.setAdjustBalance(v),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.l),
        if (s.commitError != null && !s.lostHere) ...[
          DataError(error: s.commitError!),
          const SizedBox(height: AppSpace.m),
        ],
        if (s.needsDateOrder)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s),
            child: Text(
              'Choose how your dates read first.',
              style: t.bodySmall?.copyWith(color: c.ink3),
              textAlign: TextAlign.center,
            ),
          ),
        SizedBox(
          width: double.infinity,
          child: ProgressButton(
            label: s.willImport == 0
                ? 'Nothing to add'
                : 'Add ${_count(s.willImport)} ${_noun(s.willImport)}',
            doneLabel: 'Added',
            phase: commitPhase,
            onPressed: s.canCommit ? n.commit : null,
          ),
        ),
      ],
    );
  }

  static String _date(DateFormat f, String raw) {
    final d = DateTime.tryParse(raw);
    return d == null ? raw : f.format(d.isUtc ? d.toLocal() : d);
  }
}

/// One unreadable row in words. The server echoes the cell it could not read, and a cell in an amount column is an
/// amount: with the balance hidden that text is replaced by fixed words.
String _problemText(ImportIssue e, {required bool hidden}) {
  final amountField = const {'amount', 'debit', 'credit'}.contains(e.field);
  if (hidden && amountField) return '${e.field}: Cannot read the amount';
  return e.field.isEmpty ? e.message : '${e.field}: ${e.message}';
}

/// An Add ended without an answer for the file and account on screen. Said once, with a way to put it away.
class _LostAnswer extends StatelessWidget {
  const _LostAnswer({required this.accountName, required this.onDismiss});
  final String? accountName;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => InlineMessage(
    message:
        'The server did not answer. Some rows may have been added to ${accountName ?? 'this account'}, so the file was read again. Check the numbers, then add what is left.',
    icon: Icons.sync_problem_rounded,
    warn: true,
    action: TextButton(onPressed: onDismiss, child: const Text('Dismiss')),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.tone,
    this.warn = false,
  });
  final String label;
  final String value;
  final Color? tone;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: moneyStyle(
            context,
            size: 17,
            color: warn ? c.expense : (tone ?? c.ink),
          ),
        ),
        Text(label, style: t.bodySmall),
      ],
    );
  }
}

class _Done extends ConsumerWidget {
  const _Done({required this.result});
  final ImportResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final problems = result.invalidCount + result.failed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Slab(
          tint: c.income,
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.circleCheck, color: c.income),
                    const SizedBox(width: AppSpace.s),
                    Expanded(
                      child: Text(
                        result.imported == 1
                            ? 'Transaction added'
                            : 'Transactions added',
                        style: t.bodyMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                HeroFigure(
                  text: _count(result.imported),
                  paise: result.imported,
                  format: _count,
                  style: displayMoney(context, size: 48),
                ),
                const SizedBox(height: AppSpace.m),
                Wrap(
                  spacing: AppSpace.l,
                  runSpacing: AppSpace.s,
                  children: [
                    _Stat(
                      label: 'In the file',
                      value: _count(result.totalRows),
                    ),
                    _Stat(
                      label: 'Already there',
                      value: _count(result.skippedDuplicates),
                    ),
                    _Stat(
                      label: 'Left out',
                      value: _count(problems),
                      warn: problems > 0,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (result.failed > 0) ...[
          const SizedBox(height: AppSpace.s),
          InlineMessage(
            message:
                '${_count(result.failed)} ${result.failed == 1 ? 'row' : 'rows'} could not be saved. Import the file again to try them; rows already added are skipped.',
            warn: true,
          ),
        ],
        const SizedBox(height: AppSpace.l),
        FilledButton(
          onPressed: () {
            if (context.canPop()) context.pop();
          },
          child: const Text('Done'),
        ),
        const SizedBox(height: AppSpace.s),
        OutlinedButton(
          onPressed: () => ref.invalidate(importProvider),
          child: const Text('Import another file'),
        ),
      ],
    );
  }
}
