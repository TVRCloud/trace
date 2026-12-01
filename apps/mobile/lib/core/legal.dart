import 'package:url_launcher/url_launcher.dart';

import 'auth/trace_config.dart';

/// The two legal pages. They live on the website so the app and the site never differ.
enum LegalPage {
  privacy('Privacy policy', '/privacy'),
  terms('Terms of use', '/terms');

  const LegalPage(this.title, this.path);
  final String title;
  final String path;

  Uri get uri => Uri.parse('$webUrl$path');
}

/// Opens a legal page in the phone's browser. False when nothing could open it (the caller says so).
Future<bool> openLegal(
  LegalPage page, {
  Future<bool> Function(Uri uri)? launcher,
}) async {
  try {
    return await (launcher ??
        (uri) =>
            launchUrl(uri, mode: LaunchMode.externalApplication))(page.uri);
  } catch (_) {
    return false;
  }
}
