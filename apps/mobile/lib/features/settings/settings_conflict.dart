const currencyFixedText = 'Your currency is fixed once you have money in the app.';
const changedElsewhereText = 'Changed on another device. Showing the latest.';

/// What a refused settings save says. The server answers 409 with `current` (the settings as it has them) when they
/// changed on another device since this phone read them; a 409 without `current` is the rule that the currency is
/// fixed once money is in the app.
String settingsConflictText(Map<String, Object?> sent, Map<String, Object?>? current) =>
    current == null ? currencyFixedText : changedElsewhereText;
