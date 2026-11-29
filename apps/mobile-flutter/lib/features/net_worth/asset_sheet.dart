import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/idempotency.dart';
import '../../core/api/net_worth_api.dart';
import '../../core/money.dart';
import '../../core/net_worth.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheet_kit.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../goals/goal_sheets.dart' show amountInput;

/// The icon a kind of asset wears.
IconData assetIcon(AssetKind k) => switch (k) {
  AssetKind.property => LucideIcons.house,
  AssetKind.vehicle => LucideIcons.car,
  AssetKind.gold => LucideIcons.gem,
  AssetKind.investment => LucideIcons.trendingUp,
  AssetKind.other => LucideIcons.package,
};

/// What the sheet did: saved an asset, or removed one (the screen then offers
/// Undo). Null from the sheet means it was closed.
class AssetSheetResult {
  const AssetSheetResult({this.saved, this.removed});
  final ManualAsset? saved;
  final ManualAsset? removed;
}

/// Add an asset, or edit [asset].
Future<AssetSheetResult?> showAssetSheet(
  BuildContext context, {
  ManualAsset? asset,
}) => showAppSheet<AssetSheetResult>(
  context,
  detents: false,
  builder: (_) => AssetSheet(asset: asset),
);

String _errorText(Object e) {
  if (e is! ApiException) return "Couldn't save. Try again.";
  if (isOldServer(e)) {
    return "This server can't track assets from the app yet. Update the server.";
  }
  return e.plainMessage;
}

/// Name, kind, value and an optional note for something the person owns that
/// no account tracks. Editing adds a Remove action, which archives it and
/// leaves an Undo to the screen.
class AssetSheet extends ConsumerStatefulWidget {
  const AssetSheet({super.key, this.asset});
  final ManualAsset? asset;

  @override
  ConsumerState<AssetSheet> createState() => _AssetSheetState();
}

class _AssetSheetState extends ConsumerState<AssetSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.asset?.name ?? '',
  );
  late final TextEditingController _value = TextEditingController(
    text: widget.asset == null ? '' : paiseToInput(widget.asset!.value),
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.asset?.note ?? '',
  );
  late AssetKind _kind = widget.asset?.kind ?? AssetKind.property;
  final _valueFocus = FocusNode();
  SavePhase _phase = SavePhase.idle;
  bool _removing = false;
  String? _error;
  int _shake = 0;

  /// One idempotency key per distinct save, so tapping Save again after a
  /// dropped connection is applied once.
  final Map<String, String> _keys = {};

  /// One key for removing this asset: a retry after a lost answer reuses it, so the server answers from the first
  /// call instead of 404 on the already-archived asset.
  final String _removeKey = newIdempotencyKey();

  bool get _editing => widget.asset != null;
  bool get _busy => _phase != SavePhase.idle || _removing;

  /// Whole rupees and paise. A typed 0 counts (an asset worth nothing for now).
  int? get _paise {
    final s = _value.text.trim();
    if (s.isEmpty) return null;
    return parseRupeesToPaise(s) ??
        (RegExp(r'^0+(\.0{1,2})?$').hasMatch(s) ? 0 : null);
  }

  bool get _valid {
    final name = _name.text.trim();
    return name.isNotEmpty && name.length <= 60 && _paise != null;
  }

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _value, _note]) {
      c.addListener(_changed);
    }
  }

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    _note.dispose();
    _valueFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_valid || _busy) return;
    final name = _name.text.trim();
    final value = _paise!;
    final note = _note.text.trim();
    setState(() {
      _phase = SavePhase.busy;
      _error = null;
    });
    try {
      final notifier = ref.read(manualAssetsProvider.notifier);
      final key = _keys.putIfAbsent(
        jsonEncode([_editing, name, _kind.wire, value, note]),
        newIdempotencyKey,
      );
      final ManualAsset saved;
      if (_editing) {
        final a = widget.asset!;
        saved = await notifier.edit(
          a.id,
          name: name == a.name ? null : name,
          kind: _kind == a.kind ? null : _kind,
          value: value == a.value ? null : value,
          note: note.isEmpty || note == a.note ? null : note,
          clearNote: note.isEmpty && a.note != null,
          key: key,
        );
      } else {
        saved = await notifier.add(
          name: name,
          kind: _kind,
          value: value,
          note: note,
          key: key,
        );
      }
      Haptics.success();
      if (!mounted) return;
      setState(() => _phase = SavePhase.done);
      // Let the check land before the sheet goes.
      await Future<void>.delayed(
        Motion.of(context, const Duration(milliseconds: 420)),
      );
      if (mounted) Navigator.of(context).pop(AssetSheetResult(saved: saved));
    } on ApiException catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _shake++;
        _error = _errorText(e);
      });
    } catch (_) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _phase = SavePhase.idle;
        _shake++;
        _error = "Couldn't save. Try again.";
      });
    }
  }

  Future<void> _remove() async {
    final a = widget.asset;
    if (a == null || _busy) return;
    setState(() {
      _removing = true;
      _error = null;
    });
    try {
      await ref.read(manualAssetsProvider.notifier).archive(a.id, key: _removeKey);
      Haptics.select();
      if (mounted) Navigator.of(context).pop(AssetSheetResult(removed: a));
    } on ApiException catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _removing = false;
        _shake++;
        _error = _errorText(e);
      });
    } catch (_) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _removing = false;
        _shake++;
        _error = "Couldn't remove it. Try again.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _editing ? 'Edit asset' : 'New asset',
            leading: SheetAction(
              'Cancel',
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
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
                    HeroAmountField(
                      fieldKey: const ValueKey('asset-value'),
                      controller: _value,
                      focusNode: _valueFocus,
                      semanticLabel: 'What it is worth',
                      enabled: !_busy,
                      inputFormatters: [amountInput],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'What it is worth today',
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpace.l),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: AppSpace.s,
                      runSpacing: AppSpace.s,
                      children: [
                        for (final k in AssetKind.values)
                          _KindTile(
                            kind: k,
                            selected: k == _kind,
                            onTap: _busy
                                ? null
                                : () {
                                    if (k == _kind) return;
                                    Haptics.select();
                                    setState(() => _kind = k);
                                  },
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.l),
                    Semantics(
                      label: 'Name',
                      child: TextField(
                        key: const ValueKey('asset-name'),
                        controller: _name,
                        enabled: !_busy,
                        maxLength: 60,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: c.ink.withValues(alpha: 0.07),
                          labelText: 'Name',
                          hintText: 'Flat in Pune, Activa, gold coins',
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.m),
                    Semantics(
                      label: 'Note',
                      child: TextField(
                        key: const ValueKey('asset-note'),
                        controller: _note,
                        enabled: !_busy,
                        maxLength: 200,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: c.ink.withValues(alpha: 0.07),
                          labelText: 'Note (optional)',
                          counterText: '',
                        ),
                      ),
                    ),
                    if (_editing) ...[
                      const SizedBox(height: AppSpace.s),
                      Center(
                        child: TextButton.icon(
                          key: const ValueKey('asset-remove'),
                          onPressed: _busy ? null : _remove,
                          style: TextButton.styleFrom(
                            foregroundColor: c.expense,
                            minimumSize: const Size(
                              AppSizes.tapTarget,
                              AppSizes.tapTarget,
                            ),
                          ),
                          icon: const Icon(LucideIcons.trash2, size: 18),
                          label: Text(_removing ? 'Removing' : 'Remove asset'),
                        ),
                      ),
                    ],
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
                                  warn: true,
                                  message: _error!,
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
            child: SizedBox(
              width: double.infinity,
              child: ProgressButton(
                label: _editing ? 'Save' : 'Add asset',
                doneLabel: _editing ? 'Saved' : 'Added',
                phase: _phase,
                onPressed: _valid && !_removing ? _save : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One kind of asset as a chip with its icon; the chosen one is filled.
class _KindTile extends StatelessWidget {
  const _KindTile({
    required this.kind,
    required this.selected,
    required this.onTap,
  });
  final AssetKind kind;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: kind.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.95,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            curve: Motion.settle,
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.m,
              vertical: AppSpace.s,
            ),
            decoration: BoxDecoration(
              color: selected ? c.primary : c.ink.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  assetIcon(kind),
                  size: 18,
                  color: selected ? c.onPrimary : c.ink2,
                ),
                const SizedBox(width: AppSpace.s),
                Flexible(
                  child: Text(
                    kind.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelLarge?.copyWith(
                      color: selected ? c.onPrimary : c.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
