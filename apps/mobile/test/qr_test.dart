import 'package:trace_money/core/qr.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final key = 'etk_${'0123456789abcdef' * 4}';

  test('bare key string', () {
    final p = parseConnectQr('  $key\n');
    expect(p?.key, key);
    expect(p?.url, isNull);
  });

  test('JSON payload with url and key', () {
    final p = parseConnectQr('{"url":"https://money.example.com","key":"$key"}');
    expect(p?.key, key);
    expect(p?.url, 'https://money.example.com');
  });

  test('JSON without url', () {
    expect(parseConnectQr('{"key":"$key"}')?.url, isNull);
  });

  test('rejects anything else', () {
    for (final s in [null, '', 'hello', 'etk_short', 'etk_${'Z' * 64}', '{"key":"nope"}', '{not json', '[1,2]', 'https://x.com']) {
      expect(parseConnectQr(s), isNull, reason: '$s');
    }
  });

  group('validateServerUrl', () {
    test('https required', () {
      expect(validateServerUrl('https://money.example.com', allowEmulatorCleartext: false), isNull);
      expect(validateServerUrl('http://money.example.com', allowEmulatorCleartext: true), isNotNull);
      expect(validateServerUrl('money.example.com', allowEmulatorCleartext: false), isNotNull);
      expect(validateServerUrl('', allowEmulatorCleartext: false), isNotNull);
      expect(validateServerUrl('https://u:p@money.example.com', allowEmulatorCleartext: false), isNotNull);
    });
    test('emulator cleartext only in debug', () {
      expect(validateServerUrl('http://10.0.2.2:3000', allowEmulatorCleartext: true), isNull);
      expect(validateServerUrl('http://10.0.2.2:3000', allowEmulatorCleartext: false), isNotNull);
    });
    test('normalize strips trailing slashes', () {
      expect(normalizeServerUrl(' https://money.example.com// '), 'https://money.example.com');
    });
  });
}
