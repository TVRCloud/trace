// ignore_for_file: invalid_use_of_protected_member
// Part of the account sheet's State: it calls setState from an extension on that State.
part of 'account_sheet.dart';

extension _AccountFormSharing on _AccountFormState {
  void _chooseAvailable(bool on) {
    Haptics.select();
    setState(() {
      // Switching over carries the figure across, so the line under the field stays the same.
      final limit = _typedLimit;
      if (on && limit != null && _available.text.trim().isEmpty) {
        final owed = _parseSigned(_opening.text);
        if (owed != null && owed >= 0 && owed <= limit) _available.text = paiseToInput(limit - owed);
      }
      if (!on) {
        final opening = _openingNow();
        if (opening != null) _opening.text = opening == 0 ? '' : _signedInput(-opening);
      }
      _byAvailable = on;
    });
    _touched();
  }

  /// Sharing a limit (ADR 0028): a yes or no, offered when a card it may share with exists; after yes, those cards
  /// (of the same bank, or any card while no bank is set, with a hint to pick the bank).
  Widget _sharing() {
    final all = ref.watch(managedAccountsProvider).value ?? const <Account>[];
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final options = _shareOptions(all);
    final on = _shareWith != null;
    const why = 'Some banks give one limit across your cards, like a Visa and its RuPay twin.';
    Widget error() => _shareError == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: AppSpace.s),
            child: Semantics(
              liveRegion: true,
              child: Text(_shareError!, key: const Key('shareError'), style: t.bodySmall?.copyWith(color: c.expense)),
            ),
          );

    if (options.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupedSection(
            dividerIndent: AppSpace.gutter,
            children: [
              MergeSemantics(
                child: ListRow(
                  key: const Key('shareSwitch'),
                  title: 'Shares its limit with another card',
                  trailing: Switch(
                    value: on,
                    onChanged: _busy ? null : (v) => _chooseShare(v ? options.first.id : null, options),
                  ),
                  onTap: _busy ? null : () => _chooseShare(on ? null : options.first.id, options),
                ),
              ),
              if (on)
                for (final o in options)
                  AccountPickRow(
                    key: ValueKey('share-${o.id}'),
                    account: o,
                    hidden: ref.watch(balanceHiddenProvider),
                    selected: _shareWith == o.id,
                    onTap: () {
                      if (!_busy && _shareWith != o.id) _chooseShare(o.id, options);
                    },
                  ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, 0),
            child: Text(why, style: t.bodySmall?.copyWith(color: c.ink2)),
          ),
          if (on && _institution == null)
            Padding(
              key: const Key('shareBankHint'),
              padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.xs, AppSpace.gutter, 0),
              child: Text('Pick the bank to see only its cards.', style: t.bodySmall?.copyWith(color: c.ink2)),
            ),
          error(),
        ],
      ),
    );
  }

  /// On a shared limit: one bill with the other cards, or a bill of its own.
  Widget _billPills() {
    if (_shareWith == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    void pick(bool together) {
      Haptics.select();
      setState(() {
        _togetherChosen = true;
        _togetherChoice = together;
      });
      // One bill with the other card: start from the bill and due day that card has.
      final partner = (ref.read(managedAccountsProvider).value ?? const <Account>[]).where((o) => o.id == _shareWith).firstOrNull;
      if (together && partner?.card != null) {
        if (_billing.text.trim().isEmpty && partner!.card!.billDay != null) _billing.text = partner.card!.billDay.toString();
        if (_due.text.trim().isEmpty && partner!.card!.dueDay != null) _due.text = partner.card!.dueDay.toString();
      }
      _touched();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Bill', style: t.labelLarge),
          const SizedBox(height: AppSpace.s),
          Wrap(
            spacing: AppSpace.s,
            runSpacing: AppSpace.s,
            children: [
              AccountPickPill(label: 'Its own bill', selected: !_together, onTap: _busy ? null : () => pick(false)),
              AccountPickPill(label: 'One bill with the other card', selected: _together, onTap: _busy ? null : () => pick(true)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _networkPills() {
    return Wrap(
      spacing: AppSpace.s,
      runSpacing: AppSpace.s,
      children: [
        for (final n in cardNetworks)
          AccountPickPill(
            label: cardNetworkLabel(n),
            selected: _network == n,
            onTap: _busy
                ? null
                : () {
                    Haptics.select();
                    setState(() => _network = n);
                    _touched();
                  },
          ),
      ],
    );
  }

  /// "Colour: swatch, Change" until the person opens it; the colour is already chosen for them.
  Widget _colourRow() {
    if (_colourOpen) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_heading('Colour'), _swatches()]);
    }
    final c = context.colors;
    // A new account not yet picked wears its type's own metal, as the preview card does.
    final automatic = !_editing && _colorChoice == null;
    final shown = automatic ? AppGradients.account(_type).first : (accountColorOf(_color) ?? accountTypeColor(_type));
    return Padding(
      // 24 above like any block; the 48 dp Change button already holds 12 below the text, and the next heading adds its 24.
      padding: const EdgeInsets.only(top: AppSpace.l),
      child: Wrap(
        key: const Key('colourRow'),
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.m,
        children: [
          Text('Colour', style: Theme.of(context).textTheme.titleSmall?.copyWith(color: c.ink)),
          Semantics(
            label: automatic ? 'Automatic colour' : accountColorName(_color),
            child: Container(
              key: const Key('colourSwatch'),
              width: 24,
              height: 24,
              decoration: BoxDecoration(shape: BoxShape.circle, color: shown),
            ),
          ),
          TextButton(
            key: const Key('colourChange'),
            onPressed: _busy ? null : () => setState(() => _colourOpen = true),
            child: const Text('Change'),
          ),
        ],
      ),
    );
  }

  Widget _swatches() {
    final c = context.colors;
    Widget dot({
      required String? key,
      required Color fill,
      required String label,
    }) {
      final on = _color == key;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        child: Pressable(
          scale: 0.88,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _busy
                ? null
                : () {
                    Haptics.select();
                    setState(() {
                      _colorChoice = key;
                      _colourOpen = false;
                    });
                    _touched();
                  },
            child: SizedBox(
              width: AppSizes.tapTarget,
              height: AppSizes.tapTarget,
              child: Center(
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.settle,
                  width: on ? 38 : 30,
                  height: on ? 38 : 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: fill,
                    border: Border.all(
                      color: on ? c.ink : Colors.transparent,
                      width: 2.5,
                    ),
                    boxShadow: on
                        ? [
                            BoxShadow(
                              color: fill.withValues(alpha: 0.5),
                              blurRadius: 12,
                            ),
                          ]
                        : const [],
                  ),
                  child: AnimatedOpacity(
                    duration: Motion.of(context, Motion.fast),
                    opacity: on ? 1 : 0,
                    child: const Icon(
                      LucideIcons.check,
                      size: 18,
                      color: AppFixed.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Wrap(
      children: [
        for (final w in accountSwatches)
          dot(key: w.key, fill: w.color, label: w.name),
      ],
    );
  }
}
