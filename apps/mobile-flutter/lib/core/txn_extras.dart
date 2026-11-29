import 'dart:async';
import 'dart:io' show Directory, File;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'api/api_error.dart';
import 'api/budgets_api.dart' show isOldServer;
import 'api/txn_extras_api.dart';

// Tags, split purchases and receipt photos on a transaction. The server's
// rules live in the web repo (`src/lib/tags.ts`, `split-service.ts`,
// `receipt-service.ts`); this file repeats the limits so the form can say no
// before a request.

const maxTags = 10;
const maxTagLength = 40;
const maxSplitLines = 20;
const minSplitLines = 2;
const maxReceiptsPerTransaction = 5;

/// The server refuses more than 3 MB; stay a little under it.
const maxReceiptBytes = 2900000;

/// Longest side of a stored receipt photo, in pixels.
const receiptLongSide = 2000;

/// Server-owned tags look like `loan:abc`, `repayment:...`, `credit_statement:...`
/// (a colon); `loan_principal` is one too. None of them is the person's to see or edit.
bool isLinkTag(String tag) => tag.contains(':') || tag == 'loan_principal';

/// The tags the person put on a transaction.
List<String> userTags(Iterable<String> tags) => [
  for (final t in tags)
    if (!isLinkTag(t)) t,
];

/// How the server stores a tag: trimmed, one space between words, lower case.
String normaliseTag(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// Why [raw] cannot be added to [current], or null when it can.
String? tagProblem(String raw, List<String> current) {
  final tag = normaliseTag(raw);
  if (tag.isEmpty) return null;
  if (tag.length > maxTagLength) return 'Tags can be up to $maxTagLength characters.';
  if (tag.contains(':') || tag.contains(';')) return "Tags can't contain : or ;";
  if (current.contains(tag)) return 'Already added.';
  if (current.length >= maxTags) return 'Up to $maxTags tags.';
  return null;
}

/// The user's own tags, most used first, to suggest while typing. An older
/// server (no route) or a failed call just means no suggestions.
final tagSuggestionsProvider = FutureProvider.autoDispose<List<String>>((ref) async {
  try {
    final all = await ref.watch(txnExtrasApiProvider).tags();
    return [
      for (final e in all)
        if (!isLinkTag(e.tag)) e.tag,
    ];
  } on ApiException {
    return const <String>[];
  }
});

/// The receipts of one transaction (metadata only), oldest first.
final transactionReceiptsProvider = FutureProvider.autoDispose.family<List<ReceiptMeta>, String>(
  (ref, id) => ref.watch(txnExtrasApiProvider).receipts(id),
);

/// One receipt's image bytes, kept in memory only while something shows it
/// (plus a short grace so scrolling back does not fetch again). Nothing is
/// written to disk; Disconnect invalidates this and the other receipt, tag
/// and split providers so no photo outlives the account in memory.
final receiptImageProvider = FutureProvider.autoDispose.family<Uint8List, String>((ref, id) async {
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 2), link.close);
  ref.onDispose(timer.cancel);
  return ref.watch(txnExtrasApiProvider).receiptBytes(id);
});

/// What to tell the person about a failed tag, split or receipt call. An old
/// server (404 without the API's own envelope) says to update it.
String extrasErrorMessage(Object error, {required String what}) {
  if (error is ApiException) {
    if (isOldServer(error)) return 'Update the server to use $what.';
    switch (error.reason) {
      case 'TOO_LARGE':
        return 'That photo is too large. Try a smaller one.';
      case 'UNSUPPORTED_TYPE':
        return 'Only JPEG, PNG, WebP or HEIC photos work.';
      case 'TOO_MANY':
        return 'A transaction can have up to $maxReceiptsPerTransaction receipts.';
      case 'QUOTA_EXCEEDED':
        return "You've reached your receipt storage limit. Delete some receipts first.";
    }
    if (error.code == 'CONFLICT' || error.status == 409) {
      // The server says why (a statement, a loan, a refund, an unreviewed
      // capture, too many receipts, or that it was busy): show its words.
      if (error.message.trim().isNotEmpty) return error.message.trim();
      return what == 'splits'
          ? "This transaction can't be split right now: it may be linked to a statement, a loan or a refund, or the server was busy."
          : 'That clashes with what is saved. Try again.';
    }
    if (error.code == 'NOT_FOUND') {
      return what == 'receipts' ? 'That receipt or its transaction no longer exists.' : 'This transaction no longer exists.';
    }
    return error.userMessage;
  }
  return 'Something went wrong. Try again.';
}

/// Where a receipt photo comes from.
enum ReceiptSource { camera, gallery }

/// Takes or picks a receipt photo, already shrunk under the server's limit.
/// A seam so tests do not need the camera.
abstract class ReceiptPicker {
  /// Null when the person cancelled.
  Future<Uint8List?> pick(ReceiptSource source);
}

class ImageReceiptPicker implements ReceiptPicker {
  /// [cacheDir] stands in for the app's cache folder (a test).
  const ImageReceiptPicker({this.cacheDir});
  final Future<Directory?> Function()? cacheDir;

  /// True when [path] is inside the app's cache folder: only a copy image_picker made there is ours to delete. A
  /// photo picked from the person's own storage, or any path outside the cache, is never touched.
  Future<bool> _isOurCopy(String path) async {
    try {
      final dir = await (cacheDir?.call() ?? getTemporaryDirectory());
      if (dir == null) return false;
      return path.startsWith('${dir.path}/');
    } on Object {
      return false;
    }
  }

  @override
  Future<Uint8List?> pick(ReceiptSource source) async {
    final file = await ImagePicker().pickImage(
      source: source == ReceiptSource.camera ? ImageSource.camera : ImageSource.gallery,
      // Re-encoded on the phone, so even a HEIC or a 50 MP photo arrives small.
      maxWidth: receiptLongSide.toDouble(),
      maxHeight: receiptLongSide.toDouble(),
      imageQuality: 80,
    );
    if (file == null) return null;
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } finally {
      // The photo is only wanted in memory (it goes to the server and nowhere else): do not leave the copy
      // image_picker made in the cache folder. Only a path inside the cache folder is deleted; the original it
      // copied from, if any, is the person's own and is never touched.
      try {
        if (await _isOurCopy(file.path)) await File(file.path).delete();
      } on Object {
        // Gone already, or in use: the next wipe removes it.
      }
    }
    return compressReceipt(bytes);
  }
}

final receiptPickerProvider = Provider<ReceiptPicker>((ref) => const ImageReceiptPicker());

/// The photo could not be brought under [maxReceiptBytes].
class ReceiptTooLarge implements Exception {
  const ReceiptTooLarge();
}

/// The file is not an image the app can read (a HEIC the decoder does not
/// know, a damaged file), or is so many pixels that reading it could run the
/// phone out of memory.
class ReceiptUnreadable implements Exception {
  const ReceiptUnreadable();
}

/// Most pixels the app will decode itself (about 100 MB as RGBA). The picker
/// already scales photos to [receiptLongSide], so this only stops a stray file.
const maxDecodePixels = 25000000;

/// Returns [bytes] when they already fit; otherwise shrinks them to a JPEG
/// under [maxReceiptBytes]: long side [receiptLongSide], quality 80, then
/// lower quality, then smaller, until it fits. Throws [ReceiptTooLarge] when
/// the file cannot be read as an image or never gets small enough. Runs off
/// the main isolate. Throws [ReceiptUnreadable] for a file it cannot decode.
Future<Uint8List> compressReceipt(Uint8List bytes) async {
  if (bytes.length <= maxReceiptBytes) return bytes;
  final out = await compute(reencodeReceipt, bytes);
  if (out == null) throw const ReceiptTooLarge();
  return out;
}

/// Re-encodes [bytes] as a JPEG under [maxReceiptBytes], upright (the EXIF
/// orientation is baked into the pixels, since a re-encode drops the tag).
/// Null when even the smallest try is too big. Throws [ReceiptUnreadable]
/// for something that is not a readable image or has too many pixels. Public
/// for tests; the app calls it through [compressReceipt].
Uint8List? reencodeReceipt(Uint8List bytes, {int maxPixels = maxDecodePixels}) {
  final decoder = img.findDecoderForData(bytes);
  if (decoder == null) throw const ReceiptUnreadable();
  final info = decoder.startDecode(bytes);
  if (info == null || info.width <= 0 || info.height <= 0 || info.width * info.height > maxPixels) {
    throw const ReceiptUnreadable();
  }
  final decoded = decoder.decode(bytes);
  if (decoded == null) throw const ReceiptUnreadable();
  final upright = img.bakeOrientation(decoded);
  var side = receiptLongSide;
  for (var round = 0; round < 6; round++) {
    final long = math.max(upright.width, upright.height);
    final scaled = long > side
        ? img.copyResize(
            upright,
            width: upright.width >= upright.height ? side : null,
            height: upright.height > upright.width ? side : null,
            interpolation: img.Interpolation.average,
          )
        : upright;
    for (final quality in const [80, 65, 50]) {
      final jpg = Uint8List.fromList(img.encodeJpg(scaled, quality: quality));
      if (jpg.length <= maxReceiptBytes) return jpg;
    }
    side = (side * 0.75).round();
    if (side < 600) break;
  }
  return null;
}
