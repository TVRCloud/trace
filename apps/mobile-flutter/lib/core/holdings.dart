import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/holdings_api.dart';
import 'api/idempotency.dart';
import 'net_worth.dart';
import 'providers.dart';

final holdingsApiProvider = Provider<HoldingsApi>((ref) => HoldingsApi(ref.watch(reviewApiProvider).call));

/// The holdings with their totals, kinds and upcoming SIPs. A write goes to the server first; then the list is
/// asked for again, because one change moves the totals, the kinds and the SIPs. Auto-disposed: the realtime
/// dispatcher only refreshes what exists, so a closed screen does not keep reloading. The `holdings` realtime event
/// refreshes it when another device changes something.
class HoldingsNotifier extends AsyncNotifier<HoldingsResult> {
  @override
  Future<HoldingsResult> build() {
    _latest++; // a reload still in flight from before is now older than this load
    return ref.watch(holdingsApiProvider).list();
  }

  HoldingsApi get _api => ref.read(holdingsApiProvider);

  /// Which reload started last. A slower, older answer must not overwrite a newer one, so only the latest-started
  /// reload (or load) is applied.
  int _latest = 0;

  Future<void> refresh() async {
    if (!ref.mounted) return;
    final mine = ++_latest;
    final next = await AsyncValue.guard(_api.list);
    if (!ref.mounted || mine != _latest) return;
    // A failed refresh keeps what is on screen.
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// A holding moved what the person owns, so net worth loads again. Skipped once this notifier is gone: a write
  /// that reached the server is applied either way, and an open net worth hears of it from the realtime event.
  Future<void> _moved(String? id) async {
    if (!ref.mounted) return;
    if (id != null) ref.invalidate(holdingDetailProvider(id));
    ref.invalidate(netWorthProvider);
    await refresh();
  }

  /// [key] is one idempotency key per user action: a retry of the same save reuses it, so the server applies it
  /// once.
  Future<Holding> create({
    required String name,
    required HoldingKind kind,
    String? note,
    String? units,
    int? invested,
    int? currentValue,
    SipInput? sip,
    FdInput? fd,
    String? key,
  }) async {
    final h = await _api.create(
      name: name,
      kind: kind,
      note: note,
      units: units,
      invested: invested,
      currentValue: currentValue,
      sip: sip,
      fd: fd,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    await _moved(null);
    return h;
  }

  Future<Holding> edit(
    String id, {
    String? name,
    String? note,
    bool clearNote = false,
    String? units,
    bool clearUnits = false,
    int? invested,
    SipInput? sip,
    bool clearSip = false,
    FdInput? fd,
    String? key,
  }) async {
    final h = await _api.update(
      id,
      name: name,
      note: note,
      clearNote: clearNote,
      units: units,
      clearUnits: clearUnits,
      invested: invested,
      sip: sip,
      clearSip: clearSip,
      fd: fd,
      idempotencyKey: key ?? newIdempotencyKey(),
    );
    await _moved(id);
    return h;
  }

  Future<Holding> setValue(String id, {int? value, String? price, String? key}) async {
    final h = await _api.setValue(id, value: value, price: price, idempotencyKey: key ?? newIdempotencyKey());
    await _moved(id);
    return h;
  }

  Future<void> archive(String id, {String? key}) async {
    await _api.archive(id, idempotencyKey: key ?? newIdempotencyKey());
    if (!ref.mounted) return;
    // Gone at once; the totals come with the reload.
    final cur = state.value;
    if (cur != null) {
      final left = [
        for (final h in cur.holdings)
          if (h.id != id) h,
      ];
      // Totals and kinds are worked out again from what is left, so the hero and the Plan tile drop it at once even
      // if the reload that follows fails; the reload then puts the server's own figures back.
      final kinds = <HoldingKind, List<Holding>>{};
      for (final h in left) {
        (kinds[h.kind] ??= []).add(h);
      }
      state = AsyncData(
        HoldingsResult(
          holdings: left,
          totals: HoldingTotals.of(left),
          byKind: [
            for (final e in kinds.entries.toList()..sort((a, b) => a.key.index.compareTo(b.key.index)))
              KindTotal(
                kind: e.key,
                count: e.value.length,
                invested: e.value.fold<int>(0, (s, h) => s + h.invested),
                value: e.value.fold<int>(0, (s, h) => s + h.value),
                gain: e.value.fold<int>(0, (s, h) => s + h.gain),
              ),
          ],
          upcomingSips: [
            for (final s in cur.upcomingSips)
              if (s.holdingId != id) s,
          ],
        ),
      );
    }
    await _moved(id);
  }
}

final holdingsProvider = AsyncNotifierProvider.autoDispose<HoldingsNotifier, HoldingsResult>(HoldingsNotifier.new);

/// One holding with its last manual values, for its sheet.
final holdingDetailProvider = FutureProvider.autoDispose.family<HoldingDetail, String>(
  (ref, id) => ref.watch(holdingsApiProvider).detail(id),
);
