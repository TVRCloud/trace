import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/legal.dart';

void main() {
  test('the pages live on the website', () {
    expect(LegalPage.privacy.uri.path, '/privacy');
    expect(LegalPage.terms.uri.path, '/terms');
    expect(LegalPage.privacy.uri.scheme, 'https');
  });

  test('openLegal opens the page and reports failure', () async {
    Uri? seen;
    expect(
      await openLegal(
        LegalPage.terms,
        launcher: (u) async {
          seen = u;
          return true;
        },
      ),
      isTrue,
    );
    expect(seen?.path, '/terms');
    expect(
      await openLegal(LegalPage.terms, launcher: (_) async => false),
      isFalse,
    );
    expect(
      await openLegal(
        LegalPage.terms,
        launcher: (_) async => throw Exception('no browser'),
      ),
      isFalse,
    );
  });
}
