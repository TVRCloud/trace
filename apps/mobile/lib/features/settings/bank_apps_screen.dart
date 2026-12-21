import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/native/capture_native.dart';
import '../../core/providers.dart';
import '../../shared/haptics.dart';
import '../../shared/sheets.dart';
import '../../shared/top_bar.dart' show ModalCloseButton;
import '../../shared/skeleton.dart';
import '../../shared/widgets/messages.dart';
import '../../shared/widgets/rows.dart';
import '../../shared/widgets/states.dart';
import '../../theme/tokens.dart';
import 'skeleton_group.dart';

final installedAppsProvider = FutureProvider.autoDispose<List<InstalledApp>>((ref) => ref.watch(captureNativeProvider).listInstalledApps());

class BankAppsScreen extends ConsumerStatefulWidget {
  const BankAppsScreen({super.key});
  @override
  ConsumerState<BankAppsScreen> createState() => _BankAppsScreenState();
}

class _BankAppsScreenState extends ConsumerState<BankAppsScreen> {
  Set<String>? _selected;
  Set<String>? _initial;
  String _query = '';
  bool _closing = false;

  /// Each tick is saved at once, one save after the other, each writing what is ticked by then. A failed save puts the
  /// tick back and says so, so Done never sits dead and back never drops a change.
  Future<void> _queue = Future.value();

  late final CaptureNative _native;
  ScaffoldMessengerState? _messenger;

  @override
  void initState() {
    super.initState();
    // Read once: a save queued behind another may run after this screen is gone, and must not touch ref or context.
    _native = ref.read(captureNativeProvider);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  Future<void> _persist(String package, bool wasSelected) => _queue = _queue.then((_) async {
    final selected = _selected;
    if (selected == null) return;
    try {
      await _native.setBankApps(selected.toList());
    } catch (_) {
      if (!mounted) return;
      setState(() => wasSelected ? _selected!.add(package) : _selected!.remove(package));
      _messenger?.showSnackBar(const SnackBar(content: Text("Couldn't save the bank apps. Try again.")));
    }
  });

  /// Everything is already saved; Done waits for the last save and closes (once, so a double tap cannot pop twice).
  Future<void> _done() async {
    if (_closing) return;
    setState(() => _closing = true);
    await _queue;
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(installedAppsProvider);
    return Scaffold(
      appBar: AppBar(
        leadingWidth: ModalCloseButton.leadingWidth,
        leading: ModalCloseButton(tooltip: 'Close', onPressed: () => unawaited(_done())),
        title: const Text('Bank apps'),
        actions: [
          SheetAction('Done', strong: true, onPressed: _selected == null || _closing ? null : _done),
          const SizedBox(width: AppSpace.s),
        ],
      ),
      body: switch (apps) {
        AsyncData(:final value) => _list(value),
        AsyncError() => Padding(
          padding: EdgeInsets.fromLTRB(AppSpace.gutter, ModalCloseButton.contentTopOf(context), AppSpace.gutter, AppSpace.gutter),
          child: InlineMessage(
            warn: true,
            message: "Couldn't list the apps on this phone.",
            action: TextButton(onPressed: () => ref.invalidate(installedAppsProvider), child: const Text('Try again')),
          ),
        ),
        _ => ListView(
          padding: EdgeInsets.fromLTRB(AppSpace.gutter, ModalCloseButton.contentTopOf(context), AppSpace.gutter, AppSpace.xl),
          children: [
            // The loaded list's shape: the search field, then the apps with their package line and a check slot.
            SkeletonRegion(
              label: 'Loading apps',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    enabled: false,
                    decoration: InputDecoration(prefixIcon: Icon(LucideIcons.search), hintText: 'Search apps'),
                  ),
                  SkeletonGroupedSection(
                    headerText: '3 selected',
                    rows: [
                      for (var i = 0; i < 8; i++)
                        SkeletonRowSpec('Bank app', subtitle: 'com.example.bankapp', trailingWidth: 24),
                    ],
                    footer:
                        'Pick the banking and UPI apps whose payment notifications should be captured. Other apps are never read.',
                  ),
                ],
              ),
            ),
            SizedBox(key: Key('appsEnd'), height: 0),
          ],
        ),
      },
    );
  }

  Widget _list(List<InstalledApp> apps) {
    // Selection as first loaded decides the order, so rows don't jump
    // while the user taps.
    _initial ??= apps.where((a) => a.selected).map((a) => a.packageName).toSet();
    _selected ??= {..._initial!};
    final q = _query.toLowerCase();
    final shown = apps.where((a) => q.isEmpty || a.label.toLowerCase().contains(q) || a.packageName.contains(q)).toList()
      ..sort((a, b) {
        final sa = _initial!.contains(a.packageName) ? 0 : 1;
        final sb = _initial!.contains(b.packageName) ? 0 : 1;
        return sa != sb ? sa - sb : a.label.toLowerCase().compareTo(b.label.toLowerCase());
      });
    final c = context.colors;
    const palette = [RowColors.blue, RowColors.green, RowColors.indigo, RowColors.teal, RowColors.amber, RowColors.red];
    return ListView(
      padding: EdgeInsets.fromLTRB(AppSpace.gutter, ModalCloseButton.contentTopOf(context), AppSpace.gutter, AppSpace.xl),
      children: [
        TextField(
          decoration: const InputDecoration(prefixIcon: Icon(LucideIcons.search), hintText: 'Search apps'),
          onChanged: (v) => setState(() => _query = v),
        ),
        if (shown.isEmpty)
          const EmptyState(icon: LucideIcons.searchX, title: 'No apps match')
        else
          GroupedSection(
            header: '${_selected!.length} selected',
            footer: 'Pick the banking and UPI apps whose payment notifications should be captured. Other apps are never read.',
            children: [
              for (final a in shown)
                Semantics(
                  checked: _selected!.contains(a.packageName),
                  child: ListRow(
                    leading: RowIcon(
                      null,
                      letter: a.label.isEmpty ? '?' : a.label.characters.first.toUpperCase(),
                      color: palette[a.packageName.hashCode.abs() % palette.length],
                    ),
                    title: a.label,
                    subtitle: a.packageName,
                    trailing: SizedBox(
                      width: 24,
                      child: _selected!.contains(a.packageName) ? Icon(LucideIcons.check, color: c.ink, size: 22) : null,
                    ),
                    onTap: () {
                      Haptics.select();
                      final was = _selected!.contains(a.packageName);
                      setState(() => was ? _selected!.remove(a.packageName) : _selected!.add(a.packageName));
                      unawaited(_persist(a.packageName, was));
                    },
                  ),
                ),
            ],
          ),
        const SizedBox(key: Key('appsEnd'), height: 0),
      ],
    );
  }
}
