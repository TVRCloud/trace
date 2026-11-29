import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/api/refunds_api.dart';
import '../../core/refunds.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';
import '../review/refund_widgets.dart';

/// Review > Possible refunds: credits that look like the money back for an
/// earlier expense, each tied to that expense with a yes or no. A card stays
/// in place after the answer (showing it, with Undo for a yes); the list
/// reloads when the screen is left or pulled.
class RefundsScreen extends ConsumerStatefulWidget {
  const RefundsScreen({super.key});

  @override
  ConsumerState<RefundsScreen> createState() => _RefundsScreenState();
}

class _RefundsScreenState extends ConsumerState<RefundsScreen> {
  late final ProviderContainer _container = ProviderScope.containerOf(
    context,
    listen: false,
  );
  late final RefundActions _actions = RefundActions(_container, refresh: false);
  bool _answered = false;

  Future<void> _reload() async {
    if (_answered) {
      _answered = false;
      refreshAfterRefundWrite(_container);
    } else {
      ref.invalidate(refundSuggestionsProvider);
    }
    await ref
        .read(refundSuggestionsProvider.future)
        .then((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(refundSuggestionsProvider);
    final t = Theme.of(context).textTheme;
    final children = switch (async) {
      AsyncData(:final value) when value.isEmpty => [
        const EmptyState(
          icon: Icons.undo_rounded,
          title: 'No refunds to check',
          message: 'When money comes back for something you bought, it shows up here to match.',
        ),
      ],
      AsyncData(:final value) => _list(t, value),
      AsyncError(:final error) when isOldServer(error) => [
        const EmptyState(
          icon: Icons.system_update_alt_rounded,
          title: 'Update the server',
          message: 'This server is too old to match refunds.',
        ),
      ],
      AsyncError(:final error) => [
        ErrorState(
          message: error is ApiException
              ? error.userMessage
              : "Couldn't load possible refunds.",
          onRetry: () => ref.invalidate(refundSuggestionsProvider),
        ),
      ],
      _ => const [
        Skeleton(height: 250, radius: AppRadii.lg),
        SizedBox(height: AppSpace.m),
        Skeleton(height: 250, radius: AppRadii.lg),
      ],
    };
    return DetailScaffold(
      title: 'Refunds',
      onRefresh: _reload,
      children: children,
    );
  }

  List<Widget> _list(TextTheme t, List<RefundSuggestion> items) => [
    Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.m),
      child: Text(
        items.length == 1
            ? 'One credit looks like money back.'
            : '${items.length} credits look like money back.',
        style: t.bodyMedium,
      ),
    ),
    for (final (i, s) in items.indexed)
      if (s.original != null)
        staggered(
          i,
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.m),
            child: RefundMatchCard(
              key: ValueKey('refund-${s.id}'),
              creditId: s.id,
              creditAmount: s.amount,
              creditTitle: s.description.trim().isNotEmpty
                  ? s.description.trim()
                  : 'Money back',
              original: s.original!,
              actions: _actions,
              onSettled: (_) => _answered = true,
            ),
          ),
        ),
  ];
}
