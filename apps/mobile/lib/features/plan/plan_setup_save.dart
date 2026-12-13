// ignore_for_file: invalid_use_of_protected_member
// Part of _PlanSetupSheetState: methods on the State, split out to keep files short.
part of 'plan_setup_sheet.dart';

extension _PlanSetupSave on _PlanSetupSheetState {
  Future<void> _save(List<Category> cats) async {
    final income = _incomePaise;
    final split = _split;
    if (income == -1) {
      setState(() => _error = 'Enter your take-home pay, like 88000.');
      return;
    }
    if (split.error != null) {
      setState(() => _error = split.error);
      return;
    }
    final s = _settings!;
    final settingsChanges = <String, Object?>{
      if (income != s.monthlyIncome) 'monthlyIncome': income,
      if (split.split != s.split)
        'split': split.split == null
            ? null
            : {'needs': split.split!.needs, 'wants': split.split!.wants, 'savings': split.split!.savings},
    };
    final items = bucketChanges(_origBuckets, _buckets);
    final add = _addDefaults ? [for (final d in missingPlanDefaults(cats)) d.key] : const <String>[];
    final accounts = [
      for (final e in _savingsOn.entries)
        if (_origSavings[e.key] != e.value) (id: e.key, on: e.value),
    ];
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
      _offline = null;
      _slow = false;
    });
    final settings = ref.read(settingsProvider.notifier);
    final plan = ref.read(planApiProvider);
    final accountsApi = ref.read(accountsApiProvider);
    final result = await ref
        .read(saveRunnerProvider)
        .run<void>(
          () async {
            if (settingsChanges.isNotEmpty) await settings.save(settingsChanges);
            if (items.isNotEmpty || add.isNotEmpty) await plan.putBuckets(items, addDefaults: add);
            for (final a in accounts) {
              await accountsApi.update(a.id, {'countsAsSavings': a.on});
            }
          },
          onSlow: () {
            if (mounted) setState(() => _slow = true);
          },
        );
    if (!mounted) return;
    switch (result) {
      case Saved<void>():
        Haptics.success();
        _refreshAfterSave(ref.container);
        SheetDiscardGuard.setDirty(context, false);
        setState(() => _phase = SavePhase.done);
        await Future<void>.delayed(Motion.of(context, const Duration(milliseconds: 450)));
        if (mounted) Navigator.of(context).pop(_firstTime ? 'Plan started' : 'Plan saved');
      case SaveOffline<void>():
        Haptics.warn();
        setState(() {
          _phase = SavePhase.idle;
          _offline = result;
        });
      case SaveConflict<void>():
        Haptics.warn();
        setState(() {
          _phase = SavePhase.idle;
          _error = 'Changed on another device. Close this and open it again to see the latest values.';
        });
      case SaveFailed<void>():
        Haptics.warn();
        setState(() {
          _phase = SavePhase.idle;
          _error = result.message;
        });
    }
  }

  Future<void> _queue() async {
    final offline = _offline;
    if (offline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(pendingWritesProvider.notifier).add(kind: 'plan', label: 'Your plan', writes: offline.writes);
    if (!mounted) return;
    SheetDiscardGuard.setDirty(context, false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text("Saved on this phone. It's sent when the connection is back.")));
    Navigator.of(context).pop();
  }
}

/// Refreshes everything the plan setup changes: settings, categories, accounts, the plan, Overview and the weekly
/// review.
void _refreshAfterSave(ProviderContainer container) {
  container.invalidate(categoriesProvider);
  container.read(accountsLoaderProvider).clear();
  container.invalidate(accountsProvider);
  container.invalidate(managedAccountsProvider);
  container.invalidate(planProvider);
  container.invalidate(weeklyReviewProvider);
  unawaited(container.read(homeProvider.notifier).refresh().catchError((_) {}));
}
