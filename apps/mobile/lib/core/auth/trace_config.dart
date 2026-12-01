/// Where the Trace API lives. Release builds use production; a debug run against a local API passes
/// `--dart-define=API_URL=http://10.0.2.2:8787` (the emulator's name for the computer).
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://api.trace-money.workers.dev',
);

/// The Trace website: the privacy policy and terms are published there so the app and the site share one copy.
const webUrl = String.fromEnvironment('WEB_URL', defaultValue: 'https://app.trace-money.workers.dev');
