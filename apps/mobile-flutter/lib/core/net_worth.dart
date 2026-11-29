import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/idempotency.dart';
import 'api/net_worth_api.dart';
import 'providers.dart';

final netWorthApiProvider = Provider<NetWorthApi>(
  (ref) => NetWorthApi(ref.watch(reviewApiProvider).call),
);

class NetWorthRangeNotifier extends Notifier<NetWorthRange> {
  @override
  NetWorthRange build() => NetWorthRange.d90;

  void pick(NetWorthRange r) => state = r;
}

final netWorthRangeProvider =
    NotifierProvider<NetWorthRangeNotifier, NetWorthRange>(
      NetWorthRangeNotifier.new,
    );

/// Net worth for the picked range. Changing the range reloads it but keeps
/// the old numbers on screen until the new ones land. Balance, loan and
/// manual asset changes refresh it through the realtime events.
class NetWorthNotifier extends AsyncNotifier<NetWorth> {
  @override
  Future<NetWorth> build() =>
      ref.watch(netWorthApiProvider).get(ref.watch(netWorthRangeProvider));

  Future<void> refresh() async {
    if (!ref.mounted) return;
    final range = ref.read(netWorthRangeProvider);
    final api = ref.read(netWorthApiProvider);
    final next = await AsyncValue.guard(() => api.get(range));
    if (!ref.mounted) return;
    // A failed refresh keeps what is on screen.
    if (next.hasValue || !state.hasValue) state = next;
  }
}

/// Auto-disposed: the realtime dispatcher only refreshes what `exists`, so a closed screen must not keep
/// refetching the 90-day history on every transaction, account or loan event.
final netWorthProvider =
    AsyncNotifierProvider.autoDispose<NetWorthNotifier, NetWorth>(
      NetWorthNotifier.new,
    );

/// What shows in the manual assets list, newest first. Writes go to the
/// server first and its answer replaces the row; every write also asks net
/// worth to load again, since the figure moved.
class ManualAssetsNotifier extends AsyncNotifier<List<ManualAsset>> {
  @override
  Future<List<ManualAsset>> build() => ref.watch(netWorthApiProvider).assets();

  NetWorthApi get _api => ref.read(netWorthApiProvider);

  Future<void> refresh() async {
    if (!ref.mounted) return;
    final next = await AsyncValue.guard(_api.assets);
    if (!ref.mounted) return;
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// Net worth moved. Skipped once this notifier is gone: whoever still shows net worth hears about the change
  /// from the realtime event, and a write that has reached the server is applied either way.
  void _moved() {
    if (ref.mounted) ref.invalidate(netWorthProvider);
  }

  /// [key] is one idempotency key per user action: a retry of the same save
  /// reuses it, so the server applies it once.
  Future<ManualAsset> add({
    required String name,
    required AssetKind kind,
    required int value,
    String? note,
    String? key,
  }) async {
    final asset = await _api.create(
      name: name,
      kind: kind,
      value: value,
      note: note,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    if (!ref.mounted) return asset; // the write reached the server; the screen is gone
    state = AsyncData([asset, ...?state.value]);
    _moved();
    return asset;
  }

  Future<ManualAsset> edit(
    String id, {
    String? name,
    AssetKind? kind,
    int? value,
    String? note,
    bool clearNote = false,
    String? key,
  }) async {
    final asset = await _api.update(
      id,
      name: name,
      kind: kind,
      value: value,
      note: note,
      clearNote: clearNote,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    if (!ref.mounted) return asset;
    state = AsyncData([
      for (final a in state.value ?? const <ManualAsset>[])
        if (a.id == id) asset else a,
    ]);
    _moved();
    return asset;
  }

  Future<void> archive(String id, {String? key}) async {
    await _api.archive(id, idempotencyKey: key ?? newIdempotencyKey());
    if (!ref.mounted) return;
    state = AsyncData([
      for (final a in state.value ?? const <ManualAsset>[])
        if (a.id != id) a,
    ]);
    _moved();
  }
}

final manualAssetsProvider =
    AsyncNotifierProvider.autoDispose<ManualAssetsNotifier, List<ManualAsset>>(
      ManualAssetsNotifier.new,
    );
