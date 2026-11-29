import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/idempotency.dart';
import 'api/tax_api.dart';
import 'data.dart' show dataFilesProvider;
import 'providers.dart';

final taxApiProvider = Provider<TaxApi>((ref) => TaxApi(ref.watch(reviewApiProvider)));

/// The financial year the Tax screen shows: its start year, or null for the current one. Back to the current year
/// each time the screen is opened.
class TaxYearNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void pick(int? fy) => state = fy;
}

final taxYearProvider = NotifierProvider.autoDispose<TaxYearNotifier, int?>(TaxYearNotifier.new);

/// Whether the person has opened the Tax year screen in this session. Until then the Plan tile is a plain row and
/// nothing is fetched for it: the summary is a whole year of figures, too much to load on every Plan visit for one
/// number nobody asked for yet.
class TaxOpenedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;
}

final taxOpenedProvider = NotifierProvider<TaxOpenedNotifier, bool>(TaxOpenedNotifier.new);

/// One financial year (this one for null). Auto-disposed: the realtime dispatcher only refreshes what exists, so a
/// closed screen does not keep refetching on every transaction.
final taxSummaryProvider = FutureProvider.autoDispose.family<TaxSummary, int?>(
  (ref, fy) => ref.watch(taxApiProvider).summary(fy: fy),
);

/// What a switch on the "what counts as deductible" sheet is doing right now.
class TaxCategoriesState {
  const TaxCategoriesState({this.pending = const {}, this.error});

  /// Category -> the state it is being turned to. The switch shows this while the request is out.
  final Map<String, bool> pending;
  final Object? error;
}

/// Turning categories on and off. Each change goes to the server as a small difference (add or remove one name), so
/// two quick changes, or one from another screen, cannot overwrite each other. When it lands, every year's figures
/// are loaded again, since what counts as deductible moved.
class TaxCategoriesNotifier extends Notifier<TaxCategoriesState> {
  @override
  TaxCategoriesState build() => const TaxCategoriesState();

  /// Lower case and trimmed, as the server keeps names.
  static String keyOf(String category) => category.trim().toLowerCase();

  Future<void> toggle(String category, bool on) async {
    final key = keyOf(category);
    if (key.isEmpty || state.pending.containsKey(key)) return;
    state = TaxCategoriesState(pending: {...state.pending, key: on});
    // The change is on its way to the server whether or not the sheet stays open: keep this alive until it lands so the
    // years behind it are loaded again.
    final link = ref.keepAlive();
    Object? failure;
    try {
      await ref
          .read(taxApiProvider)
          .changeCategories(add: on ? [key] : const [], remove: on ? const [] : [key], idempotencyKey: newIdempotencyKey());
      if (ref.mounted) ref.invalidate(taxSummaryProvider);
    } on Object catch (e) {
      failure = e;
    }
    if (ref.mounted) state = TaxCategoriesState(pending: {...state.pending}..remove(key), error: failure);
    link.close();
  }

  void clearError() {
    if (state.error != null) state = TaxCategoriesState(pending: state.pending);
  }
}

final taxCategoriesProvider = NotifierProvider.autoDispose<TaxCategoriesNotifier, TaxCategoriesState>(
  TaxCategoriesNotifier.new,
);

enum TaxSharePhase { idle, busy }

class TaxShareState {
  const TaxShareState({this.phase = TaxSharePhase.idle, this.error});
  final TaxSharePhase phase;
  final Object? error;
}

/// "Share summary": downloads the year as CSV and hands it to the share sheet.
class TaxShareNotifier extends Notifier<TaxShareState> {
  @override
  TaxShareState build() => const TaxShareState();

  /// A spreadsheet reads a file as UTF-8 only when it starts with this mark.
  static const bom = '﻿';

  Future<void> share(int fy) async {
    if (state.phase == TaxSharePhase.busy) return;
    state = const TaxShareState(phase: TaxSharePhase.busy);
    try {
      final file = await ref.read(taxApiProvider).export(fy: fy);
      if (!ref.mounted) return;
      final csv = file.csv.startsWith(bom) ? file.csv : '$bom${file.csv}';
      await ref.read(dataFilesProvider).shareCsv(csv: csv, fileName: file.fileName);
      if (!ref.mounted) return;
      state = const TaxShareState();
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = TaxShareState(error: e);
    }
  }
}

final taxShareProvider = NotifierProvider.autoDispose<TaxShareNotifier, TaxShareState>(TaxShareNotifier.new);
