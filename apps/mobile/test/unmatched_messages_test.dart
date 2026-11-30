import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/native/capture_native.dart';
import 'package:trace_money/features/settings/unmatched_messages_screen.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

KeptMessage _msg(String id, String text, {String sender = 'VM-HDFCBK', int at = 1790404440000}) => KeptMessage(
  id: id,
  channel: CaptureChannel.sms,
  sender: sender,
  receivedAtMillis: at,
  text: text,
);

Future<FakeNative> _open(WidgetTester t, List<KeptMessage> items) async {
  usePhone(t, logical: const Size(400, 1600));
  final native = FakeNative()..unmatched.addAll(items);
  await t.pumpWidget(harness(screen: const UnmatchedMessagesScreen(), brightness: Brightness.light, native: native));
  await t.pumpAndSettle();
  return native;
}

void main() {
  testWidgets('an empty log says nothing is unmatched', (t) async {
    await _open(t, const []);
    expect(find.text('Nothing unmatched'), findsOneWidget);
    expect(find.text('Share masked copy'), findsNothing);
  });

  testWidgets('lists each message with its sender and text', (t) async {
    await _open(t, [_msg('a', 'Your statement is ready, total due Rs 4,200'), _msg('b', 'Offer: 10% cashback', sender: 'AX-AXISBK')]);
    expect(find.text('2 messages'), findsOneWidget);
    expect(find.text('VM-HDFCBK'), findsOneWidget);
    expect(find.text('AX-AXISBK'), findsOneWidget);
    expect(find.textContaining('total due Rs 4,200'), findsOneWidget);
    expect(find.text('Share masked copy'), findsOneWidget);
  });

  testWidgets('Clear asks first, then empties the log', (t) async {
    final native = await _open(t, [_msg('a', 'Your statement is ready')]);
    await t.tap(find.text('Clear'));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: findDialog, matching: find.text('Clear')));
    await t.pumpAndSettle();
    expect(native.calls, contains('clearUnmatched'));
    expect(find.text('Nothing unmatched'), findsOneWidget);
  });

  test('the shared copy hides balances, long numbers and masked digits', () {
    final text = UnmatchedMessagesScreen.exportText([
      _msg('a', 'Rs 250.00 debited from A/c XX1234 UPI Ref 426912345678. Avl Bal Rs 9,876.54'),
    ]);
    expect(text, contains('Rs 250.00'));
    expect(text, isNot(contains('1234')));
    expect(text, isNot(contains('426912345678')));
    expect(text, isNot(contains('9,876')));
    expect(text, contains('VM-HDFCBK'));
  });

  test('a phone number used as the sender is hidden too', () {
    final text = UnmatchedMessagesScreen.exportText([_msg('a', 'hello', sender: '+919876543210')]);
    expect(text, isNot(contains('9876543210')));
  });
}
