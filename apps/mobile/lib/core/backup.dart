import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import 'api/backup_api.dart';
import 'share_origin.dart';
import 'providers.dart';

final backupApiProvider = Provider<BackupApi>(
  (ref) => BackupApi(ref.watch(reviewApiProvider).request),
);

/// The file side of a backup, behind a seam so tests do not need a phone: choose a file, and hand one over.
abstract class BackupFiles {
  /// Lets the person choose a backup file. Null when they back out. Throws [BackupFileProblem] when the choice
  /// is too big, not text or not a backup (nothing is sent anywhere).
  Future<BackupFile?> pick();

  /// Writes [text] to a temporary file called [name] in the app's own cache and opens the share sheet with it.
  /// The file is not removed when the sheet closes: the app that receives it may read the content URI later, and
  /// if the person backs out of the share sheet the backup can still be shared again without asking the server for
  /// another. It is removed by the next [share], by [discard], and by the sweep when the app starts.
  Future<void> share(String name, String text);

  /// Removes every temporary backup file this app made.
  Future<void> discard();
}

class DeviceBackupFiles implements BackupFiles {
  /// [cache] and [sharer] are for tests: the folder to write the share file in (the app's cache when null) and what
  /// opens the share sheet.
  DeviceBackupFiles({this._cache, Future<void> Function(ShareParams)? sharer})
    : _sharer = sharer ?? SharePlus.instance.share;

  final Directory? _cache;
  final Future<void> Function(ShareParams) _sharer;

  /// Folders made for sharing start with this, so a sweep finds only ours.
  static const folderPrefix = 'etbackup-';

  /// Removes every leftover backup folder in the app's cache. Run when the app starts and before each share, so a
  /// file never stays long after it was shared, even if the app was closed before it could clean up.
  static Future<void> sweepStale({Directory? cache}) async {
    try {
      final tmp = cache ?? await getTemporaryDirectory();
      await for (final e in tmp.list(followLinks: false)) {
        if (e is Directory &&
            e.uri.pathSegments
                .where((p) => p.isNotEmpty)
                .last
                .startsWith(folderPrefix)) {
          try {
            await e.delete(recursive: true);
          } on FileSystemException {
            // In use or already gone.
          }
        }
      }
    } on Object {
      // No cache folder here (a test, an unsupported platform): nothing to sweep.
    }
  }

  @override
  Future<BackupFile?> pick() async {
    final picked = await FilePicker.pickFiles(
      dialogTitle: 'Choose a backup file',
    );
    if (picked.isEmpty) return null;
    final f = picked.first;
    try {
      // The size is asked for before anything is read, so a big file is never loaded into memory.
      final size = await f.length();
      if (size == null) {
        throw const BackupFileProblem("Couldn't open that file.");
      }
      if (size > maxBackupFileBytes) {
        throw const BackupFileProblem(
          'This file is too big to restore here. A backup file is at most about 4 MB.',
        );
      }
      final Uint8List bytes;
      try {
        bytes = await f.readAsBytes();
      } on FileSystemException {
        throw const BackupFileProblem("Couldn't open that file.");
      }
      return await parseBackupBytes(f.name, bytes);
    } finally {
      // The picker copies the choice into the app's cache; it is not needed once read.
      try {
        await FilePicker.clearTemporaryFiles();
      } on Object {
        // Nothing to clear, or not supported here.
      }
    }
  }

  @override
  Future<void> share(String name, String text) async {
    await sweepStale(cache: _cache);
    // The app's own cache: on Android that is private to this app, not shared storage.
    final tmp = _cache ?? await getTemporaryDirectory();
    final dir = await tmp.createTemp(folderPrefix);
    final file = File('${dir.path}/$name');
    await file.writeAsString(text, flush: true);
    await _sharer(
      ShareParams(
        files: [
          XFile(file.path, mimeType: 'application/octet-stream', name: name),
        ],
        fileNameOverrides: [name],
        subject: 'Expense Tracker backup',
        sharePositionOrigin: shareOrigin(),
      ),
    );
  }

  @override
  Future<void> discard() => sweepStale(cache: _cache);
}

final backupFilesProvider = Provider<BackupFiles>((ref) => DeviceBackupFiles());
