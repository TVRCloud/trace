// ignore_for_file: invalid_use_of_protected_member
// Part of the account sheet's State: it calls setState from an extension on that State.
part of 'account_sheet.dart';

/// Where a field's helper text starts inside the field's column (the theme's field padding); the owed summary under
/// the opening field uses the same value so the two read as one block.
const double _helperInset = AppSpace.gutter + 4;

extension _AccountFormFields on _AccountFormState {
  /// The colour the person picked (or the saved one on an edit); null while a new account is still on its type's own
  /// metal. The stored colour of a new account is chosen for them (`autoColourFor`) but is only drawn on the Accounts
  /// rows, never on the card art, so the preview does not show it until it is picked.
  Color? get _pickedColour => _colorChoice != null || _editing ? accountColorOf(_color) : null;

  /// The glow behind the preview: the picked colour, or the face the card really has (a network's metal, else the type's).
  Color get _glow =>
      _pickedColour ??
      ((_credit ? AppGradients.network(_network) : null) ?? AppGradients.account(_type)).first;

  Widget _preview() {
    final shown = Account(
      id: a?.id ?? 'preview',
      name: _name.text.trim().isEmpty ? (_editing ? a!.name : 'New account') : _name.text.trim(),
      type: _type,
      balance: a?.balance ?? 0,
      card: _credit
          ? CardDetails(
              network: _network,
              lastFour: _fourDigits.hasMatch(_last4.text.trim()) ? _last4.text.trim() : null,
              nameOnCard: _holder.text.trim().isEmpty ? null : _holder.text.trim(),
            )
          : null,
      matchDigits: !_credit ? _digitsNow().where(_fourDigits.hasMatch).toList() : const [],
    );
    const lift = 1.2;
    return ExcludeSemantics(
      child: SizedBox(
        // Exactly the lifted card: it starts 16 under the header like any first content, and the glow bleeds out.
        height: AccountCard.heightOf(context) * lift,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            // The chosen colour spills out behind the card as a glow.
            TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: _glow),
              duration: Motion.of(context, Motion.slow),
              builder: (_, col, _) => Container(
                width: AccountCard.width * lift * 0.9,
                height: AccountCard.heightOf(context) * lift * 0.8,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.xl),
                  boxShadow: [
                    BoxShadow(
                      color: (col ?? _glow).withValues(alpha: 0.5),
                      blurRadius: 56,
                      spreadRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSwitcher(
              duration: Motion.of(context, Motion.base),
              switchInCurve: Motion.settle,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: ScaleTransition(
                  scale: Tween(begin: 0.9, end: 1.0).animate(anim),
                  child: child,
                ),
              ),
              child: Transform.scale(
                key: ValueKey('$_type|$_network'),
                scale: lift,
                child: AccountCard(
                  account: shown,
                  hidden: false,
                  tint: _pickedColour,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A field heading with the gap above it; over a bare field, so it sits on the field's edge.
  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.l),
    child: FieldHeading(text),
  );

  /// The six account types as tiles; a selected tile lifts and takes the
  /// type's colour. An existing account's type is fixed, so only it shows.
  Widget _typeTiles() {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final cols = large ? 2 : 3;
    const gap = AppSpace.s;
    final types = _editing ? [_type] : accountTypes;
    return LayoutBuilder(
      builder: (_, box) {
        final w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final type in types)
              SizedBox(
                width: w,
                child: AccountPickTile(
                  icon: accountIcon(type),
                  label: accountTypeLabel(type),
                  color: accountTypeColor(type),
                  selected: type == _type,
                  onTap: _editing || _busy
                      ? null
                      : () {
                          Haptics.select();
                          setState(() => _type = type);
                          _touched();
                        },
                ),
              ),
          ],
        );
      },
    );
  }

  void _chooseShare(String? id, List<Account> options) {
    Haptics.select();
    // Joining a limit shows that limit; going back to a limit of its own brings back the one typed before.
    if (_shareWith == null) _ownLimit = _limit.text;
    setState(() {
      _shareChosen = true;
      _shareChoice = id;
      _shareError = null;
      if (id == null) {
        _togetherChosen = true;
        _togetherChoice = false;
      }
    });
    final limit = id == null ? null : options.firstWhere((o) => o.id == id).card?.creditLimit;
    if (id == null) {
      _restoreOwnLimit();
    } else if (limit != null) {
      _limit.text = paiseToInput(limit);
    }
    _touched();
  }

  Future<void> _pickBank() async {
    final choice = await showInstitutionPicker(context, selectedId: _institution);
    if (choice == null || !mounted) return;
    final before = _shareWith;
    setState(() {
      _bankChosen = true;
      _bankChoice = choice.id;
    });
    // A limit shared with a card of the old bank no longer fits: back to the card's own limit.
    if (before != null && _shareWith == null) _restoreOwnLimit();
    _touched();
  }

  /// The Bank row: opens the bank list; while it is a guess from the name it says so.
  Widget _bankField() {
    final bank = institutionById(_institution);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Bank'),
        AccountFieldTrigger(
          key: const Key('bankField'),
          label: 'Bank',
          value: bank?.name ?? 'Add a bank',
          muted: bank == null,
          helper: _bankGuessed ? 'Picked from the name. Tap to change' : null,
          error: _bankError,
          onTap: _busy ? null : _pickBank,
        ),
      ],
    );
  }

  /// The opening figure. Not a card: "Opening balance", signed. A card: "Amount you owe now", typed positive, or
  /// with "I know my available credit instead" the available figure (owed is the limit minus it), and a live line
  /// with what the card will show: "₹0 owed · ₹30,000 available". A card with transactions keeps the opening owed only.
  Widget _openingField() {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final prefix = '${currencySymbol(baseCurrencyCode).trim()} ';
    if (!_credit) {
      return TextField(
        key: const Key('openingBalance'),
        controller: _opening,
        enabled: !_busy,
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        decoration: InputDecoration(
          labelText: 'Opening balance',
          helperText: 'What the account holds today',
          prefixText: prefix,
        ),
      );
    }
    // A card with transactions: the field is still the opening figure, so it says when that was.
    final moved = _hasMoved;
    final shared = _shareWith != null;
    final field = _useAvailable
        ? TextField(
            key: const Key('availableNow'),
            controller: _available,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Available to spend now',
              helperText: 'What your bank app shows you can still spend',
              helperMaxLines: 3,
              errorText: _availableProblem(),
              errorMaxLines: 3,
              prefixText: prefix,
            ),
          )
        : TextField(
            key: const Key('openingBalance'),
            controller: _opening,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: moved ? 'Amount you owed when you added it' : 'Amount you owe now',
              helperText: "What's on your card today, not your limit or available credit.",
              helperMaxLines: 3,
              prefixText: prefix,
            ),
          );
    final after = _cardBalanceAfter();
    final limit = _typedLimit;
    String? line;
    if (after != null) {
      final owed = -after;
      // The same figure the row shows (`cardBalance`), so the sheet and the row read alike.
      final figure = cardBalance(after).text;
      line = limit == null || shared ? figure : '$figure · ${formatWhole((limit - owed).clamp(0, limit))} available';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        if (line != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(_helperInset, AppSpace.s, _helperInset, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(line, key: const Key('owedPreview'), style: moneyFor(context, MoneySize.small, color: c.ink2)),
            ),
          ),
        if (!moved) const SizedBox(height: AppSpace.m),
        if (!moved)
          GroupedSection(
            children: [
              // Not a ListRow: its title and subtitle cut to one line at 1x, and both lines here must read in full.
              MergeSemantics(
                child: InkWell(
                  key: const Key('availableSwitch'),
                  onTap: _busy || shared ? null : () => _chooseAvailable(!_useAvailable),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: ListRow.minHeight),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.s),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'I know my available credit instead',
                                  style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500, color: shared ? c.ink2 : c.ink),
                                ),
                                if (shared)
                                  Text(
                                    'Not for a shared limit: the available figure covers every card on it.',
                                    style: t.bodySmall?.copyWith(color: c.ink2),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpace.s),
                          Switch(value: _useAvailable, onChanged: _busy || shared ? null : _chooseAvailable),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        if (!shared && _useAvailable)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, AppSpace.s, AppSpace.gutter, 0),
            child: Text('We work out what you owe: the credit limit minus what is available.', style: t.bodySmall?.copyWith(color: c.ink2)),
          ),
      ],
    );
  }
}
