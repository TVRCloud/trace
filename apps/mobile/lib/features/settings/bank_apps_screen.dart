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
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    await ref.read(captureNativeProvider).setBankApps(_selected!.toList());
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(installedAppsProvider);
    return Scaffold(
      appBar: AppBar(
        leadingWidth: ModalCloseButton.leadingWidth,
        leading: ModalCloseButton(tooltip: 'Cancel', onPressed: () => context.pop()),
        title: const Text('Bank apps'),
        actions: [
          SheetAction('Done', strong: true, onPressed: _selected == null || _saving ? null : _save),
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
                      setState(() => _selected!.contains(a.packageName) ? _selected!.remove(a.packageName) : _selected!.add(a.packageName));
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
