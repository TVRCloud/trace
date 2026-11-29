import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/api_error.dart';
import 'native/update_api.g.dart';
import 'platform_capabilities.dart';
import 'prefs.dart';
import 'providers.dart';
import 'update_models.dart';
import 'version.dart';

/// Seam over the update bridge so tests don't need the platform channel.
abstract class UpdateNative {
  Future<bool> canInstallPackages();
  Future<void> openInstallPermissionSettings();
  Future<String> prepareUpdateFile();
  Future<void> installUpdate(String path);
  Future<int> clearUpdateFiles();
  Future<String?> takeInstallError();
}

class PigeonUpdateNative implements UpdateNative {
  PigeonUpdateNative([UpdateHostApi? api]) : _api = api ?? UpdateHostApi();
  final UpdateHostApi _api;

  @override
  Future<bool> canInstallPackages() => _api.canInstallPackages();
  @override
  Future<void> openInstallPermissionSettings() => _api.openInstallPermissionSettings();
  @override
  Future<String> prepareUpdateFile() => _api.prepareUpdateFile();
  @override
  Future<void> installUpdate(String path) => _api.installUpdate(path);
  @override
  Future<int> clearUpdateFiles() => _api.clearUpdateFiles();
  @override
  Future<String?> takeInstallError() => _api.takeInstallError();
}

final updateNativeProvider = Provider<UpdateNative>((ref) => PigeonUpdateNative());

/// The build this app is running (the number after "+" in the version).
final currentBuildProvider = Provider<int>((ref) => buildOf(appVersion));

/// Where the newest release comes from. Tests replace it.
typedef ReleaseSource = Future<AppRelease?> Function();
final releaseSourceProvider = Provider<ReleaseSource>((ref) {
  final api = ref.watch(reviewApiProvider);
  return api.latestRelease;
});

/// Thrown when the download link, or a redirect on the way, is not somewhere
/// the update may come from.
class UnsafeDownloadException implements Exception {
  const UnsafeDownloadException();
}

/// Where an update may be fetched from: HTTPS on the default port, no
/// credentials in the link, no raw IP address, and a host that is either the
/// person's own server or GitHub (the signed release link the backend hands
/// out points at `*.githubusercontent.com`).
bool isAllowedDownloadUri(Uri u, {String? serverHost}) {
  if (u.scheme != 'https' || u.userInfo.isNotEmpty || u.host.isEmpty) return false;
  if (u.hasPort && u.port != 443) return false;
  final host = u.host.toLowerCase();
  if (InternetAddress.tryParse(host) != null) return false;
  if (serverHost != null && host == serverHost.toLowerCase()) return true;
  bool under(String d) => host == d || host.endsWith('.$d');
  return under('github.com') || under('githubusercontent.com');
}

/// Downloads [url] to [path], following redirects by hand so every hop is
/// checked with [allowed] (Dio would follow them anywhere). At most
/// [maxHops] redirects.
Future<void> downloadChecked(
  Dio dio,
  String url,
  String path, {
  required bool Function(Uri) allowed,
  required void Function(double) onProgress,
  CancelToken? cancel,
  int maxHops = 3,
}) async {
  var current = Uri.tryParse(url);
  for (var hop = 0; hop <= maxHops; hop++) {
    if (current == null || !allowed(current)) throw const UnsafeDownloadException();
    final res = await dio.downloadUri(
      current,
      path,
      cancelToken: cancel,
      options: Options(followRedirects: false, validateStatus: (s) => s != null && s >= 200 && s < 400),
      onReceiveProgress: (received, total) {
        if (total > 0) onProgress(received / total);
      },
    );
    if ((res.statusCode ?? 200) < 300) return;
    final next = res.headers.value('location');
    current = next == null ? null : current.resolve(next);
  }
  throw const UnsafeDownloadException();
}

/// Downloads [url] to [path], reporting progress 0..1. Tests replace it.
typedef Downloader = Future<void> Function(String url, String path, void Function(double) onProgress, CancelToken cancel);
final downloaderProvider = Provider<Downloader>((ref) {
  return (url, path, onProgress, cancel) async {
    final serverHost = (await ref.read(captureNativeProvider).credentialStatus()).host;
    // No credentials: the URL is signed and short-lived, and the API key
    // must never go to another host.
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 20), receiveTimeout: const Duration(minutes: 2)));
    await downloadChecked(
      dio,
      url,
      path,
      allowed: (u) => isAllowedDownloadUri(u, serverHost: serverHost),
      onProgress: onProgress,
      cancel: cancel,
    );
  };
});

/// SHA-256 of a downloaded file as lower-case hex. Tests replace it (file
/// streams never complete under the widget tester's fake clock).
typedef FileHasher = Future<String> Function(String path);
final fileHasherProvider = Provider<FileHasher>((ref) {
  return (path) async => (await sha256.bind(File(path).openRead()).first).toString();
});

/// The signed download URL for the latest APK. Tests replace it.
final releaseUrlProvider = Provider<Future<String> Function()>((ref) => ref.watch(reviewApiProvider).releaseDownloadUrl);

enum UpdatePhase {
  /// Nothing known, or nothing to show.
  idle,
  checking,
  upToDate,
  available,

  /// Installs from this app are not allowed yet.
  needsPermission,
  downloading,

  /// Handed to Android, waiting for the person to confirm.
  installing,
  failed,
}

class UpdateState {
  const UpdateState({this.phase = UpdatePhase.idle, this.release, this.progress = 0, this.message});
  final UpdatePhase phase;
  final AppRelease? release;
  final double progress;
  final String? message;

  bool get busy => phase == UpdatePhase.checking || phase == UpdatePhase.downloading || phase == UpdatePhase.installing;

  /// There is an update the person can act on.
  bool get hasUpdate => release != null && phase != UpdatePhase.idle && phase != UpdatePhase.upToDate && phase != UpdatePhase.checking;
}

const _kLastCheck = 'update.lastCheck.v1';
const _kDismissed = 'update.dismissedBuild.v1';
const _kLastRunBuild = 'update.lastRunBuild.v1';
const _kJustUpdated = 'update.justUpdated.v1';

/// How often the automatic check may ask the server.
const updateCheckEvery = Duration(hours: 12);

/// Looks for a newer release, downloads it, verifies it and hands it to
/// Android's installer. Nothing here ever installs without the person
/// pressing the button, and nothing runs when the phone is not connected.
class AppUpdate extends Notifier<UpdateState> {
  CancelToken? _cancel;

  @override
  UpdateState build() => const UpdateState();

  /// Asks the server. [force] (the person asked) skips the 12 hour limit and
  /// reports problems; the automatic check stays silent.
  Future<void> check({bool force = false, DateTime? now}) async {
    if (state.busy) return;
    if (!ref.read(platformCapabilitiesProvider).apkUpdate) return; // only a sideloaded APK updates itself
    if (!ref.read(sessionProvider)) return;
    final prefs = ref.read(prefsProvider);
    final at = now ?? DateTime.now();
    if (!force) {
      final last = prefs?.getInt(_kLastCheck);
      if (last != null && at.difference(DateTime.fromMillisecondsSinceEpoch(last)) < updateCheckEvery) return;
    }
    if (force) state = const UpdateState(phase: UpdatePhase.checking);
    try {
      final latest = await ref.read(releaseSourceProvider)();
      await prefs?.setInt(_kLastCheck, at.millisecondsSinceEpoch);
      if (latest != null && latest.build > ref.read(currentBuildProvider)) {
        state = UpdateState(phase: UpdatePhase.available, release: latest);
      } else {
        state = UpdateState(phase: force ? UpdatePhase.upToDate : UpdatePhase.idle);
      }
    } catch (e) {
      // A failed automatic check is not worth bothering anyone about.
      state = force ? UpdateState(phase: UpdatePhase.failed, message: _words(e)) : state.copyIfChecking();
    }
  }

  /// Download, verify, install.
  Future<void> install() async {
    if (!ref.read(platformCapabilitiesProvider).apkUpdate) return;
    final release = state.release;
    if (release == null || state.phase == UpdatePhase.downloading || state.phase == UpdatePhase.installing) return;
    final native = ref.read(updateNativeProvider);
    try {
      if (!await native.canInstallPackages()) {
        state = UpdateState(phase: UpdatePhase.needsPermission, release: release);
        return;
      }
      state = UpdateState(phase: UpdatePhase.downloading, release: release);
      final url = await ref.read(releaseUrlProvider)();
      final path = await native.prepareUpdateFile();
      final cancel = _cancel = CancelToken();
      await ref.read(downloaderProvider)(url, path, (p) {
        if (state.phase == UpdatePhase.downloading) state = UpdateState(phase: UpdatePhase.downloading, release: release, progress: p);
      }, cancel);
      final expected = release.sha256;
      if (expected == null || await ref.read(fileHasherProvider)(path) != expected) {
        await native.clearUpdateFiles();
        state = UpdateState(
          phase: UpdatePhase.failed,
          release: release,
          message: expected == null
              ? "This update couldn't be verified, so it was not installed."
              : 'The download was damaged, so it was not installed. Try again.',
        );
        return;
      }
      state = UpdateState(phase: UpdatePhase.installing, release: release);
      await native.installUpdate(path);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        await native.clearUpdateFiles();
        state = UpdateState(phase: UpdatePhase.available, release: release);
      } else {
        await native.clearUpdateFiles();
        state = UpdateState(phase: UpdatePhase.failed, release: release, message: _words(e));
      }
    } catch (e) {
      await native.clearUpdateFiles();
      state = UpdateState(phase: UpdatePhase.failed, release: release, message: _words(e));
    }
  }

  void cancelDownload() => _cancel?.cancel();

  void openInstallSettings() {
    if (!ref.read(platformCapabilitiesProvider).apkUpdate) return;
    ref.read(updateNativeProvider).openInstallPermissionSettings();
  }

  /// Back in the app (from system Settings or from the install prompt).
  Future<void> onResume() async {
    final native = ref.read(updateNativeProvider);
    String? error;
    try {
      error = await native.takeInstallError();
    } catch (_) {
      return; // no bridge (a preview or test): nothing to report
    }
    final release = state.release;
    if (error != null && release != null) {
      state = UpdateState(phase: UpdatePhase.failed, release: release, message: error);
    } else if (state.phase == UpdatePhase.installing && release != null) {
      // The prompt was closed without installing and no failure came back.
      state = UpdateState(phase: UpdatePhase.available, release: release);
    } else if (state.phase == UpdatePhase.needsPermission && release != null) {
      try {
        if (await native.canInstallPackages()) state = UpdateState(phase: UpdatePhase.available, release: release);
      } catch (_) {}
    }
  }

  /// "Not now": the banner stays away until a newer build appears.
  void dismiss() {
    final build = state.release?.build;
    if (build == null) return;
    ref.read(prefsProvider)?.setInt(_kDismissed, build);
    ref.read(updateDismissedProvider.notifier).set(build);
  }

  static String _words(Object e) {
    if (e is ApiException) return e.userMessage;
    if (e is UnsafeDownloadException) return "The update link wasn't from a trusted place, so nothing was downloaded.";
    if (e is DioException) return "Couldn't download the update. Check your connection and try again.";
    return "Couldn't update. Try again.";
  }
}

extension on UpdateState {
  UpdateState copyIfChecking() => phase == UpdatePhase.checking ? const UpdateState() : this;
}

final appUpdateProvider = NotifierProvider<AppUpdate, UpdateState>(AppUpdate.new);

/// The build the person pressed "Not now" on, if any.
class UpdateDismissed extends Notifier<int?> {
  @override
  int? build() => ref.read(prefsProvider)?.getInt(_kDismissed);
  void set(int build) => state = build;
}

final updateDismissedProvider = NotifierProvider<UpdateDismissed, int?>(UpdateDismissed.new);

/// Whether Home should show the update banner.
final updateBannerProvider = Provider<bool>((ref) {
  if (!ref.watch(platformCapabilitiesProvider).apkUpdate) return false;
  final s = ref.watch(appUpdateProvider);
  final dismissed = ref.watch(updateDismissedProvider);
  return s.hasUpdate && s.release!.build != dismissed;
});

/// Runs once at launch, before the first screen. When this is a different
/// build than last time (the app was updated), removes anything the update
/// left behind and records that it happened so Home can say so once.
Future<void> runUpdateCleanup({
  required SharedPreferences prefs,
  required UpdateNative native,
  required int currentBuild,
  required String currentVersion,
}) async {
  try {
    final last = prefs.getInt(_kLastRunBuild);
    if (last == currentBuild) return;
    await native.clearUpdateFiles();
    await prefs.remove(_kLastCheck);
    final dismissed = prefs.getInt(_kDismissed);
    if (dismissed != null && dismissed <= currentBuild) await prefs.remove(_kDismissed);
    if (last != null && last < currentBuild) await prefs.setString(_kJustUpdated, currentVersion);
    await prefs.setInt(_kLastRunBuild, currentBuild);
  } catch (_) {
    // Cleanup is housekeeping: never block the app from opening.
  }
}

/// "Updated to 1.1.0" once, after an update. The note is cleared from storage
/// when it is first read, and [take] hands it out once per run, so showing it
/// as a toast can never repeat (a provider that just returned the value kept
/// it for the whole session).
class JustUpdated extends Notifier<String?> {
  @override
  String? build() {
    final prefs = ref.read(prefsProvider);
    final v = prefs?.getString(_kJustUpdated);
    if (v != null) prefs?.remove(_kJustUpdated);
    return v;
  }

  /// The version to announce, or null when there is nothing (left) to say.
  String? take() {
    final v = state;
    if (v != null) state = null;
    return v;
  }
}

final justUpdatedProvider = NotifierProvider<JustUpdated, String?>(JustUpdated.new);
