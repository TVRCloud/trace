import '../../core/offline/write_recorder.dart' show sentMatchesCurrent;

const currencyFixedText = 'Your currency is fixed once you have money in the app.';
const changedElsewhereText = 'Changed on another device. Showing the latest.';

/// What a refused settings save says. The currency clashes with the rule that it is fixed once money is in the app
/// (a different one is held now, or none is known); time zone, week start, the daily or the weekly limit clash with a
/// change made on another device. [sent] is what this phone sent, [current] the settings as the server has them.
String settingsConflictText(Map<String, Object?> sent, Map<String, Object?>? current) {
  final currency = sent['baseCurrency'];
  if (sent.containsKey('baseCurrency') && !sentMatchesCurrent({'baseCurrency': currency}, current)) {
    return currencyFixedText;
  }
  return changedElsewhereText;
}
