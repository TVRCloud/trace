import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/idempotency.dart';
import 'api/rules_api.dart';
import 'providers.dart';

final rulesApiProvider = Provider<RulesApi>(
  (ref) => RulesApi(ref.watch(reviewApiProvider).call),
);

/// The rules, in the order they run. Not a realtime resource on the server,
/// so the list lives only while the screen is open and is fetched again each
/// time it opens. Writes go to the server first and the answer replaces the
/// row, so what is on screen is what the server holds.
class RulesNotifier extends AsyncNotifier<List<CategoryRule>> {
  @override
  Future<List<CategoryRule>> build() =>
      ref.watch(rulesApiProvider).list().then(_inRunOrder);

  RulesApi get _api => ref.read(rulesApiProvider);

  /// The server already sorts by priority; this keeps rows put in or changed
  /// here in the same order (lower first, ties keep their place).
  static List<CategoryRule> _inRunOrder(List<CategoryRule> rules) {
    final indexed = [for (final (i, r) in rules.indexed) (i, r)]
      ..sort((a, b) {
        final p = a.$2.priority.compareTo(b.$2.priority);
        return p != 0 ? p : a.$1.compareTo(b.$1);
      });
    return [for (final e in indexed) e.$2];
  }

  Future<void> refresh() async {
    final next = await AsyncValue.guard(
      () async => _inRunOrder(await _api.list()),
    );
    // A failed refresh keeps what is on screen.
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// [key] is one idempotency key per user action: a retry of the same save
  /// reuses it, so the server applies it once.
  Future<CategoryRule> create({
    required RuleField field,
    required String value,
    RuleOp op = RuleOp.contains,
    String? category,
    String? merchantName,
    String? accountId,
    List<String> tags = const [],
    int? priority,
    String? key,
  }) async {
    final rule = await _api.create(
      field: field,
      value: value,
      op: op,
      category: category,
      merchantName: merchantName,
      accountId: accountId,
      tags: tags,
      priority: priority,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    if (state.hasValue) state = AsyncData(_inRunOrder([...state.value!, rule]));
    return rule;
  }

  Future<CategoryRule> edit(
    String id,
    Map<String, Object?> changes, {
    String? key,
  }) async {
    final rule = await _api.update(
      id,
      changes,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    _put(rule);
    return rule;
  }

  Future<void> setActive(CategoryRule rule, bool active) async {
    // Show the switch moving at once; roll back if the server refuses.
    _put(rule.copyWith(isActive: active));
    try {
      await edit(rule.id, {'isActive': active});
    } catch (_) {
      _put(rule);
      rethrow;
    }
  }

  Future<void> delete(String id, {String? key}) async {
    await _api.delete(id, idempotencyKey: key ?? newIdempotencyKey());
    state = AsyncData([
      for (final r in state.value ?? const <CategoryRule>[])
        if (r.id != id) r,
    ]);
  }

  /// Runs the rule one place earlier ([delta] -1) or later (+1). Priorities
  /// are renumbered 0, 10, 20 ... in the new order and only the rules whose
  /// number changed are written, so a move is a handful of small updates.
  Future<void> move(String id, int delta) async {
    final list = [...?state.value];
    final from = list.indexWhere((r) => r.id == id);
    final to = from + delta;
    if (from < 0 || to < 0 || to >= list.length) return;
    final item = list.removeAt(from);
    list.insert(to, item);
    for (final (i, r) in list.indexed) {
      final want = i * 10;
      if (r.priority == want) continue;
      final saved = await _api.update(r.id, {
        'priority': want,
      }, idempotencyKey: newIdempotencyKey());
      list[i] = saved;
    }
    state = AsyncData(_inRunOrder(list));
  }

  void _put(CategoryRule rule) {
    state = AsyncData(
      _inRunOrder([
        for (final r in state.value ?? const <CategoryRule>[])
          r.id == rule.id ? rule : r,
      ]),
    );
  }
}

final rulesProvider =
    AsyncNotifierProvider.autoDispose<RulesNotifier, List<CategoryRule>>(
      RulesNotifier.new,
    );
