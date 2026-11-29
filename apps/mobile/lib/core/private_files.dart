import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'backup.dart';
import 'data.dart';

/// The folder `share_plus` copies every file it shares into (inside the app's cache folder on Android). It clears the
/// folder itself only at the next share, so a transaction CSV could sit there for ever.
const sharePlusFolder = 'share_plus';

/// Folders this app makes for CSV exports and backup files (see `PlatformDataFiles` and `DeviceBackupFiles`).
const exportsFolder = PlatformDataFiles.folderName;
const backupFolderPrefix = DeviceBackupFiles.folderPrefix;

const _uuid = r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}';
const _imageExt = r'\.(jpe?g|png|webp|heic|heif|gif|bmp)$';

/// A file or folder at the top of the cache folder that `image_picker` made for a receipt photo. Its Android code
/// writes only three shapes there: a copy of a gallery pick in a folder named by a random UUID that holds that one
/// file (`{cache}/{uuid}/{name}`), the resized copy at the top (`{cache}/scaled_{name}`), and a camera photo named
/// by a random UUID (`{cache}/{uuid}{digits}.jpg`). Matching those shapes (and nothing looser) leaves other plugins'
/// files alone: a UUID-named folder counts only when it holds exactly one entry and that is an image file.
///
/// Accepted collision: any `scaled_*` image at the top is taken (another app part that names a file like that in
/// the cache folder would lose it on Disconnect; at start-up it must also be a day old). Nothing else in this app
/// writes such a name.
bool isImagePickerLeftover(FileSystemEntity e) {
  final name = e.uri.pathSegments.where((p) => p.isNotEmpty).last;
  if (e is Directory) {
    if (!RegExp('^$_uuid\$').hasMatch(name)) return false;
    try {
      final inside = e.listSync(followLinks: false);
      return inside.length == 1 &&
          inside.single is File &&
          RegExp(_imageExt, caseSensitive: false).hasMatch(inside.single.path);
    } on Object {
      return false;
    }
  }
  return RegExp('^scaled_.+$_imageExt', caseSensitive: false).hasMatch(name) ||
      RegExp('^$_uuid\\d*$_imageExt', caseSensitive: false).hasMatch(name);
}

/// What a wipe did: how many things it removed, and how many it could not (in use, or a failing disk).
class WipeResult {
  const WipeResult({this.removed = 0, this.failed = 0});
  final int removed;
  final int failed;
  bool get ok => failed == 0;

  WipeResult operator +(WipeResult o) => WipeResult(removed: removed + o.removed, failed: failed + o.failed);
}

/// Removes every file this app made for sharing or picking and has not removed itself: the share sheet's copies,
/// CSV exports, backup files and `image_picker`'s receipt photo copies. Never throws: a phone with no cache folder
/// (a test, an unsupported platform) wipes nothing and answers ok; things it could not delete are counted in
/// [WipeResult.failed] (no names, no paths: only the count is ever logged).
///
/// With [olderThan] only entries last changed longer ago than that go, so a start-up wipe cannot destroy a share
/// that is still in flight (the app was closed with the receiving app reading the file). Disconnect passes nothing
/// and wipes everything. [now] is for tests.
///
/// Never run when a share finishes: the receiving app may still be reading the file, so a shared file lives until
/// the next start-up (after a day) or Disconnect.
Future<WipeResult> wipePrivateFiles({Directory? cache, Duration? olderThan, DateTime? now}) async {
  Directory tmp;
  try {
    tmp = cache ?? await getTemporaryDirectory();
  } on Object {
    return const WipeResult(); // no cache folder here
  }
  final cutoff = olderThan == null ? null : (now ?? DateTime.now()).subtract(olderThan);
  var result = const WipeResult();

  bool old(FileSystemEntity e) {
    if (cutoff == null) return true;
    try {
      return e.statSync().modified.isBefore(cutoff);
    } on Object {
      return false; // cannot tell: leave it for the next wipe
    }
  }

  Future<void> remove(FileSystemEntity e) async {
    if (!old(e)) return;
    try {
      await e.delete(recursive: true);
      result += const WipeResult(removed: 1);
    } on FileSystemException {
      // Already gone is fine; anything else counts as a failure.
      if (e.existsSync()) result += const WipeResult(failed: 1);
    } on Object {
      result += const WipeResult(failed: 1);
    }
  }

  // Folders whose contents all go (each entry judged by its own age), and the folder itself once it is empty.
  Future<void> clearFolder(String name) async {
    final d = Directory('${tmp.path}/$name');
    try {
      if (!d.existsSync()) return;
      await for (final e in d.list(followLinks: false)) {
        await remove(e);
      }
      if (d.listSync().isEmpty) await d.delete();
    } on Object {
      result += const WipeResult(failed: 1);
    }
  }

  await clearFolder(sharePlusFolder);
  await clearFolder(exportsFolder);
  try {
    await for (final e in tmp.list(followLinks: false)) {
      final name = e.uri.pathSegments.where((p) => p.isNotEmpty).last;
      if (e is Directory && name.startsWith(backupFolderPrefix)) {
        await remove(e);
      } else if (isImagePickerLeftover(e)) {
        await remove(e);
      }
    }
  } on Object {
    result += const WipeResult(failed: 1);
  }
  return result;
}

/// The wipe for Disconnect and for a new key: everything, whatever its age. If something could not be removed it
/// tries once more shortly after (a file a moment ago in use), and logs only how many were left. It never blocks the
/// caller's flow on failure; the result says what is left.
Future<WipeResult> wipePrivateFilesNow({Directory? cache, Duration retryAfter = const Duration(milliseconds: 300)}) async {
  var r = await wipePrivateFiles(cache: cache);
  if (!r.ok) {
    await Future<void>.delayed(retryAfter);
    r = await wipePrivateFiles(cache: cache);
  }
  if (!r.ok) debugPrint('Disconnect: ${r.failed} shared file(s) could not be removed from the cache folder.');
  return r;
}

/// Where the app's cache folder is; a test points it at a temporary folder. Null when the platform has none.
final privateCacheDirProvider = Provider<Future<Directory?> Function()>(
  (ref) => () async {
    try {
      return await getTemporaryDirectory();
    } on Object {
      return null;
    }
  },
);

/// The wipe Disconnect and Connect run, as a provider so a test can record when it runs. Wipes everything, retries
/// once.
final privateFilesWiperProvider = Provider<Future<WipeResult> Function()>((ref) {
  final dir = ref.watch(privateCacheDirProvider);
  return () async {
    final d = await dir();
    if (d == null) return const WipeResult();
    return wipePrivateFilesNow(cache: d);
  };
});
