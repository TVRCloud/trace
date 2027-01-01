import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/native/capture_native.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/top_bar.dart' show ModalCloseButton;
import '../../shared/skeleton.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/states.dart';
import '../../theme/tokens.dart';
import 'skeleton_group.dart';

/// Letters, digits and dashes, 3 to 20 characters ("HDFCBK", "VM-HDFCBK").
final senderPattern = RegExp(r'^[A-Z0-9-]{3,20}$');

String? validateSender(String raw) {
  final s = raw.trim().toUpperCase();
  if (s.isEmpty) return 'Enter a sender';
  if (!senderPattern.hasMatch(s)) return 'Use letters, digits and dashes only, like HDFCBK';
  if (RegExp(r'^\+?\d+$').hasMatch(s)) return 'Phone numbers are never captured';
  return null;
}

class SenderAllowlistScreen extends ConsumerStatefulWidget {
  const SenderAllowlistScreen({super.key});
  @override
  ConsumerState<SenderAllowlistScreen> createState() => _SenderAllowlistScreenState();
}

class _SenderAllowlistScreenState extends ConsumerState<SenderAllowlistScreen> {
  List<String>? _items;
  bool _generic = false;
  final _ctrl = TextEditingController();
  String? _error;

  /// Every change is saved at once (the "Removed" Undo snackbar says so, and back or the X no longer drop it). Saves run
  /// one after the other, each writing what the screen shows by then.
  Future<void> _queue = Future.value();
  bool _closing = false;

  /// Bumped when the list is read again after a failed save, so a row swiped away and back is a new widget (a dismissed
  /// Dismissible must leave the tree).
  int _generation = 0;

  late final CaptureNative _native;

  @override
  void initState() {
    super.initState();
    // Read once: a save queued behind another may run after this screen is gone, and must not touch ref or context.
    _native = ref.read(captureNativeProvider);
    _load();
  }

  Future<void> _load() {
    final native = _native;
    return Future.wait([native.senderAllowlist(), native.senderGenericEnabled()]).then((v) {
      if (mounted) {
        setState(() {
          _items = [...(v[0] as List<String>)];
          _generic = v[1] as bool;
          _generation++;
        });
      }
    }, onError: (_) {});
  }

  /// Saves what the screen shows by then. If it fails, only [revert] (this one change) is undone, so edits made since
  /// stay.
  Future<void> _persist(VoidCallback revert) => _queue = _queue.then((_) => _write(revert));

  Future<void> _write(VoidCallback revert) async {
    final items = _items;
    if (items == null) return;
    try {
      await _native.setSenderAllowlist([...items]);
      await _native.setSenderGenericEnabled(_generic);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        revert();
        _generation++;
      });
      _messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text("Couldn't save the senders. Try again.")));
    }
  }

  /// The open "Removed" snackbar. Under TalkBack it never times out, and the app's messenger outlives this screen, so
  /// leaving (Save, or back) closes it: its Undo would do nothing here any more.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _undoBar;
  ScaffoldMessengerState? _messenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void dispose() {
    final bar = _undoBar;
    final messenger = _messenger;
    if (bar != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (messenger != null && messenger.mounted) bar.close();
      });
    }
    _ctrl.dispose();
    super.dispose();
  }

  void _add() {
    final err = validateSender(_ctrl.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final s = _ctrl.text.trim().toUpperCase();
    Haptics.select();
    setState(() {
      if (!_items!.contains(s)) _items!.add(s);
      _ctrl.clear();
      _error = null;
    });
    unawaited(_persist(() => _items!.remove(s)));
  }

  /// Removal is undoable, so it needs no confirmation.
  void _remove(String s) {
    final at = _items!.indexOf(s);
    if (at < 0) return;
    Haptics.select();
    setState(() => _items!.removeAt(at));
    unawaited(_persist(() {
      if (!_items!.contains(s)) _items!.insert(at.clamp(0, _items!.length), s);
    }));
    // 15 s to undo; under TalkBack or switch access (a timed Undo is hard to reach) it stays until used or dismissed (audit H10).
    final accessible = MediaQuery.accessibleNavigationOf(context);
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    _undoBar = messenger.showSnackBar(
        SnackBar(
          persist: accessible,
          duration: const Duration(seconds: 15),
          content: Text('Removed $s'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              if (!mounted || _items!.contains(s)) return;
              setState(() => _items!.insert(at.clamp(0, _items!.length), s));
              unawaited(_persist(() => _items!.remove(s)));
            },
          ),
        ),
      );
    final bar = _undoBar!;
    bar.closed.then((_) {
      if (_undoBar == bar) _undoBar = null;
    });
  }

  /// Everything is already saved; Done waits for the last save and closes (once, so a double tap cannot pop twice).
  Future<void> _done() async {
    if (_closing) return;
    _closing = true;
    await _queue;
    if (!mounted) return;
    _undoBar?.close();
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: ModalCloseButton.leadingWidth,
        leading: ModalCloseButton(tooltip: 'Close', onPressed: () => unawaited(_done())),
        // A fixed-height app bar: at large text the title shrinks to fit instead of truncating.
        title: const FittedBox(fit: BoxFit.scaleDown, child: Text('Other senders to read')),
        actions: [
          SheetAction('Done', strong: true, onPressed: _items == null ? null : _done),
          const SizedBox(width: AppSpace.s),
        ],
      ),
      body: _items == null
          ? ListView(
              padding: EdgeInsets.fromLTRB(AppSpace.gutter, ModalCloseButton.contentTopOf(context), AppSpace.gutter, AppSpace.xl),
              children: [
                // The loaded list's shape: the field, the "any sender" section, the senders section.
                SkeletonRegion(
                  label: 'Loading senders',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        enabled: false,
                        decoration: InputDecoration(
                          hintText: 'Add a sender, like HDFCBK',
                          suffixIcon: IconButton(onPressed: null, icon: Icon(LucideIcons.circlePlus)),
                        ),
                      ),
                      SkeletonGroupedSection(
                        headerText: 'Unlisted senders',
                        rows: [SkeletonRowSpec('Any bank-style sender', trailingWidth: SkeletonRowSpec.switchWidth)],
                        footer:
                            'Off: only known banks and payment apps, plus the senders you add below. On: any header shaped like '
                            'XX-NAME is read too. Anyone can fake a header, so leave this off unless a bank of yours is missed.',
                      ),
                      SkeletonGroupedSection(
                        headerText: 'Senders',
                        rows: [for (var i = 0; i < 3; i++) SkeletonRowSpec('HDFCBK')],
                        footer:
                            'Bank SMS with a standard header (like VM-HDFCBK) are recognised automatically. Add a sender only '
                            'if your phone shows it without the prefix. Swipe left to remove.',
                      ),
                    ],
                  ),
                ),
                SizedBox(key: Key('senderEnd'), height: 0),
              ],
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(AppSpace.gutter, ModalCloseButton.contentTopOf(context), AppSpace.gutter, AppSpace.xl),
              children: [
                TextField(
                  controller: _ctrl,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  decoration: InputDecoration(
                    hintText: 'Add a sender, like HDFCBK',
                    errorText: _error,
                    suffixIcon: IconButton(tooltip: 'Add sender', icon: const Icon(LucideIcons.circlePlus), onPressed: _add),
                  ),
                  onSubmitted: (_) => _add(),
                ),
                GroupedSection(
                  header: 'Unlisted senders',
                  footer:
                      'Off: only known banks and payment apps, plus the senders you add below. On: any header shaped like '
                      'XX-NAME is read too. Anyone can fake a header, so leave this off unless a bank of yours is missed.',
                  children: [
                    ListRow(
                      leading: const RowIcon(LucideIcons.shieldCheck, color: RowColors.amber),
                      title: 'Any bank-style sender',
                      trailing: Switch(
                        value: _generic,
                        onChanged: (v) {
                          final was = _generic;
                          setState(() => _generic = v);
                          unawaited(_persist(() => _generic = was));
                        },
                      ),
                    ),
                  ],
                ),
                if (_items!.isEmpty)
                  const EmptyState(icon: LucideIcons.messageSquare, title: 'No extra senders')
                else
                  GroupedSection(
                    header: 'Senders',
                    footer:
                        'Bank SMS with a standard header (like VM-HDFCBK) are recognised automatically. Add a sender only '
                        'if your phone shows it without the prefix. Swipe left to remove.',
                    children: [
                      for (final s in _items!)
                        Dismissible(
                          key: ValueKey('sender-$s-$_generation'),
                          direction: DismissDirection.endToStart,
                          onDismissed: (_) => _remove(s),
                          background: Container(
                            color: c.expense,
                            alignment: AlignmentDirectional.centerEnd,
                            padding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
                            child: const Icon(LucideIcons.trash2, color: Colors.white),
                          ),
                          child: Semantics(
                            customSemanticsActions: {CustomSemanticsAction(label: 'Remove $s'): () => _remove(s)},
                            child: ListRow(
                              leading: const RowIcon(LucideIcons.messageSquare, color: RowColors.teal),
                              title: s,
                            ),
                          ),
                        ),
                    ],
                  ),
                const SizedBox(key: Key('senderEnd'), height: 0),
              ],
            ),
    );
  }
}
