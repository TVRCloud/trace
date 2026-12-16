// ignore_for_file: invalid_use_of_protected_member
// Part of _PlanSetupSheetState: methods on the State, split out to keep files short.
part of 'plan_setup_sheet.dart';

extension _PlanSetupPages on _PlanSetupSheetState {
  Widget _heading(String text, {String? caption}) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.l, bottom: AppSpace.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(text, style: GroupedSection.headerStyle(context))),
          if (caption != null) ...[
            const SizedBox(height: 2),
            Text(caption, style: t.bodySmall?.copyWith(color: context.colors.ink2)),
          ],
        ],
      ),
    );
  }

  Widget _main(List<Category> categories, List<Account> accounts) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    final now = ref.watch(zonedNowProvider);
    final average = ref.watch(planProvider(DateTime(now.year, now.month))).value?.average;
    final hidden = ref.watch(balanceHiddenProvider);
    final income = _incomePaise;
    final base = income != null && income > 0 ? income : average;
    final split = _split.split;
    final amounts = split != null && base != null && base > 0 ? splitAmounts(base, split) : null;
    final groups = categoriesByBucket([
      for (final cat in categories)
        cat.copyWith(bucket: _buckets.containsKey(cat.id) ? _buckets[cat.id]?.wire : cat.bucket),
    ]);
    final saving = [
      for (final a in savingsCandidates(accounts))
        if (_savingsOn[a.id] ?? false) a.name,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.l),
      children: [
        _heading('Take-home pay a month'),
        Center(
          child: HeroAmountField(
            fieldKey: const Key('takeHome'),
            controller: _income,
            semanticLabel: _incomeMasked && _income.text.isEmpty ? 'Take-home pay a month, hidden' : 'Take-home pay a month',
            hintText: _incomeMasked ? '••••' : '0',
            enabled: !_busy,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
          ),
        ),
        const SizedBox(height: AppSpace.s),
        Text(
          'What lands in your account after tax and PF.',
          style: t.bodySmall?.copyWith(color: c.ink2),
          textAlign: TextAlign.center,
        ),
        if (average != null && average > 0 && income != average) ...[
          const SizedBox(height: AppSpace.xs),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Your last 3 months averaged ${planMoney(average, hidden)}.',
                style: t.bodySmall?.copyWith(color: c.ink2),
              ),
              TextButton(
                onPressed: _busy ? null : () => _income.text = paiseToInput(roundHalfAway(average, 100) * 100),
                style: TextButton.styleFrom(minimumSize: const Size(AppSizes.fieldTarget, AppSizes.fieldTarget)),
                child: const Text('Use that'),
              ),
            ],
          ),
        ],
        _heading('Split it', caption: 'Optional. Needs, wants and savings as parts of your pay.'),
        Wrap(
          spacing: AppSpace.s,
          runSpacing: AppSpace.s,
          children: [
            for (final p in splitPresets) PlanSetupChip(label: p.id, on: _choice == p.id, onTap: () => _pick(p.id)),
            PlanSetupChip(label: 'Custom', on: _choice == 'custom', onTap: () => _pick('custom')),
            PlanSetupChip(label: "Don't split", on: _choice == 'off', onTap: () => _pick('off')),
          ],
        ),
        if (_choice == 'custom') ...[
          const SizedBox(height: AppSpace.m),
          Row(
            children: [
              for (final (i, f) in [('Needs', _needs), ('Wants', _wants), ('Savings', _savings)].indexed) ...[
                if (i > 0) const SizedBox(width: AppSpace.s),
                Expanded(
                  child: TextField(
                    key: Key('custom-${f.$1.toLowerCase()}'),
                    controller: f.$2,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                    decoration: InputDecoration(labelText: f.$1, suffixText: '%'),
                  ),
                ),
              ],
            ],
          ),
          if (_split.error case final e?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s),
              child: Semantics(
                liveRegion: true,
                child: Text(e, style: t.bodySmall?.copyWith(color: c.ink2)),
              ),
            ),
        ],
        if (amounts != null) ...[
          const SizedBox(height: AppSpace.m),
          PlanSetupSplitPreview(needs: amounts.needs, wants: amounts.wants, savings: amounts.savings, hidden: hidden),
        ],
        _heading('Check your categories'),
        PlanSetupNavRow(
          key: const Key('checkCategories'),
          title: 'Check your categories',
          count: [for (final g in groups) ...g.items].length,
          onTap: () => setState(() => _page = _Page.categories),
          lines: [
            for (final g in groups)
              if (g.items.isNotEmpty)
                (
                  color: bucketColor(c, g.bucket),
                  text: '${g.bucket?.label ?? 'Not sorted'}: ${shortList([for (final i in g.items) i.name], 3)}',
                ),
          ],
        ),
        _heading('Accounts that count as savings'),
        PlanSetupNavRow(
          key: const Key('savingsAccounts'),
          title: 'Accounts that count as savings',
          count: saving.length,
          onTap: () => setState(() => _page = _Page.accounts),
          lines: [(color: null, text: saving.isEmpty ? 'None yet' : shortList(saving, 3)!)],
        ),
        _heading(
          'My own daily amount',
          caption: 'Optional. A fixed amount to spend each day. When set, Left to spend today uses it instead of your plan.',
        ),
        GroupedSection(
          children: [
            spendLimitRow(
              context,
              ref,
              rowKey: const Key('dailyLimit'),
              icon: Icons.today_rounded,
              title: 'Daily amount',
              hint: 'What you aim to spend in a day',
              key: 'dailyLimit',
              current: ref.watch(settingsProvider).value?.dailyLimit,
              done: 'Daily amount',
            ),
          ],
        ),
      ],
    );
  }

  void _pick(String choice) {
    if (_busy) return;
    setState(() => _choice = choice);
    _touched();
  }

  Widget _categoriesPage(List<Category> categories) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final live = pickableCategories(categories, 'expense');
    final missing = missingPlanDefaults(categories);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.l),
      children: [
        Text(
          'Needs are what you must pay, wants are choices, savings is money put away. Not sorted counts as spent '
          'but stays out of the split.',
          style: t.bodySmall?.copyWith(color: c.ink2),
        ),
        const SizedBox(height: AppSpace.m),
        if (missing.isNotEmpty) ...[
          GroupedSection(
            children: [
              MergeSemantics(
                child: ListRow(
                  key: const Key('addDefaults'),
                  title: 'Add ${missing.map((d) => d.name).join(' and ')}',
                  subtitle: 'For SIPs and loan payments that arrive by message',
                  trailing: Checkbox(
                    value: _addDefaults,
                    onChanged: (v) => setState(() {
                      _addDefaults = v ?? false;
                      _touched();
                    }),
                  ),
                  onTap: () => setState(() {
                    _addDefaults = !_addDefaults;
                    _touched();
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.m),
        ],
        for (final cat in live)
          PlanSetupBucketRow(
            key: ValueKey('bucket-${cat.id}'),
            category: cat,
            bucket: _buckets[cat.id],
            onChanged: (b) {
              setState(() => _buckets[cat.id] = b);
              _touched();
            },
          ),
      ],
    );
  }

  Widget _accountsPage(List<Account> accounts) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final list = savingsCandidates(accounts);
    return ListView(
      padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, AppSpace.l),
      children: [
        if (list.isEmpty)
          EmptyState(
            icon: Icons.savings_outlined,
            title: 'No savings accounts yet',
            message: 'Add a savings or investment account in Accounts, then switch it on here.',
          )
        else ...[
          GroupedSection(
            children: [
              for (final a in list)
                MergeSemantics(
                  child: ListRow(
                    key: ValueKey('saving-${a.id}'),
                    leading: RowIcon(
                      a.type == 'investment' ? LucideIcons.trendingUp : LucideIcons.piggyBank,
                      color: a.type == 'investment' ? RowColors.teal : RowColors.green,
                    ),
                    title: a.name,
                    subtitle: a.type == 'investment' ? 'Investment' : 'Savings',
                    trailing: Switch(
                      value: _savingsOn[a.id] ?? false,
                      onChanged: _busy
                          ? null
                          : (v) {
                              setState(() => _savingsOn[a.id] = v);
                              _touched();
                            },
                    ),
                    onTap: _busy
                        ? null
                        : () {
                            setState(() => _savingsOn[a.id] = !(_savingsOn[a.id] ?? false));
                            _touched();
                          },
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.s),
          Text(
            "Money moved into these counts as saved. If your salary lands in a savings account, leave it off: "
            "moving money in isn't saving.",
            style: t.bodySmall?.copyWith(color: c.ink2),
          ),
        ],
      ],
    );
  }
}
