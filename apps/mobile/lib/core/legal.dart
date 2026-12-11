import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'auth/trace_config.dart';

/// Opens a link outside the app. True when something opened it.
typedef UrlOpener = Future<bool> Function(Uri uri);

Future<bool> _launchExternal(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

/// Test seam: how the app opens a web page in the phone's browser.
final urlOpenerProvider = Provider<UrlOpener>((ref) => _launchExternal);

/// A page on the Trace website ([webUrl]).
Uri webPage(String path) => Uri.parse('$webUrl$path');

/// Password reset lives on the web (Better Auth `request-password-reset`, then `/reset-password?token=…`), so the app
/// only opens it.
Uri get forgotPasswordUri => webPage('/forgot-password');

/// Where the verify-email link sends the person once the address is confirmed.
Uri get verifyEmailCallbackUri => webPage('/app');

/// Opens [uri] in the phone's browser. False when nothing could open it (the caller says so); never throws.
Future<bool> openInBrowser(Uri uri, {UrlOpener? launcher}) async {
  try {
    return await (launcher ?? _launchExternal)(uri);
  } catch (_) {
    return false;
  }
}

/// The two legal pages. They live on the website so the app and the site never differ.
enum LegalPage {
  privacy('Privacy policy', '/privacy'),
  terms('Terms of use', '/terms');

  const LegalPage(this.title, this.path);
  final String title;
  final String path;

  Uri get uri => webPage(path);
}

/// Opens a legal page in the phone's browser. False when nothing could open it (the caller says so).
Future<bool> openLegal(LegalPage page, {UrlOpener? launcher}) => openInBrowser(page.uri, launcher: launcher);
