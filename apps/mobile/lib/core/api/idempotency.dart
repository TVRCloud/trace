import 'dart:math';

/// One key per user action (reused if that action is retried), matching the
/// backend pattern ^[A-Za-z0-9_.:-]{1,200}$.
String newIdempotencyKey({Random? random}) {
  final r = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => r.nextInt(256));
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return 'mob-$hex';
}

final RegExp idempotencyKeyPattern = RegExp(r'^[A-Za-z0-9_.:-]{1,200}$');
