import * as Application from "expo-application";
import Constants, { ExecutionEnvironment } from "expo-constants";
import * as Crypto from "expo-crypto";
import { Directory, File, Paths } from "expo-file-system";
import { getContentUriAsync } from "expo-file-system/legacy";
import * as IntentLauncher from "expo-intent-launcher";
import Storage from "expo-sqlite/kv-store";
import { Platform } from "react-native";
import { env } from "@/config/env";
import { CLIENT } from "@/lib/telemetry/reporter";
import { toHex } from "../utils/update-rules";

// In-app updates for the sideloaded APK (ADR 0023): ask our API for the latest
// release, download the APK over HTTPS into the app's private cache, check its
// SHA-256, and hand it to Android's installer (which also checks that it's
// signed with the same key). Nothing installs without the person's tap.

export type LatestRelease = { version: string; build: number; notes: string; size: number; sha256: string | null; url: string; publishedAt: string };

const KEYS = { lastCheck: "update.lastCheckedAt", dismissed: "update.dismissedBuild", seenBuild: "update.lastSeenBuild" };
const UPDATES_DIR = new Directory(Paths.cache, "updates");
const FLAG_GRANT_READ_URI_PERMISSION = 1;
const FLAG_ACTIVITY_NEW_TASK = 0x10000000;

/** Updates only exist for our own Android builds: not Expo Go, not development, not other platforms. */
export const updatesSupported =
  Platform.OS === "android" && !__DEV__ && Constants.executionEnvironment !== ExecutionEnvironment.StoreClient;

/** This build's versionCode. */
export function currentBuild(): number {
  return Number(Application.nativeBuildVersion ?? 0);
}

export function currentVersion(): string {
  return Application.nativeApplicationVersion ?? "";
}

export async function fetchLatestRelease(): Promise<LatestRelease | null> {
  const res = await fetch(`${env.apiUrl}/api/app/update`, {
    headers: { "x-trace-client": CLIENT },
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) throw new Error(`Update check failed (${res.status})`);
  return ((await res.json()) as { latest: LatestRelease | null }).latest;
}

function readNumber(key: string): number | null {
  try {
    const raw = Storage.getItemSync(key);
    return raw === null ? null : Number(raw);
  } catch {
    return null;
  }
}

function writeNumber(key: string, value: number | null) {
  try {
    if (value === null) Storage.removeItemSync(key);
    else Storage.setItemSync(key, String(value));
  } catch {
    // Storage is a convenience here; without it the app just checks again.
  }
}

export const updateStore = {
  lastCheckedAt: () => readNumber(KEYS.lastCheck),
  setLastCheckedAt: (at: number) => writeNumber(KEYS.lastCheck, at),
  dismissedBuild: () => readNumber(KEYS.dismissed),
  dismiss: (build: number) => writeNumber(KEYS.dismissed, build),
  /**
   * On the first launch of a new build: clears leftovers and the "Not now" for
   * builds now installed, and returns the version to announce once (null otherwise).
   */
  takeJustUpdated(): string | null {
    const build = currentBuild();
    const seen = readNumber(KEYS.seenBuild);
    if (seen === build) return null;
    writeNumber(KEYS.seenBuild, build);
    writeNumber(KEYS.lastCheck, null);
    const dismissed = readNumber(KEYS.dismissed);
    if (dismissed !== null && dismissed <= build) writeNumber(KEYS.dismissed, null);
    removeDownloads();
    // The very first install isn't an update.
    return seen === null ? null : currentVersion();
  },
};

/** Deletes anything left in the private updates folder. */
export function removeDownloads() {
  try {
    if (UPDATES_DIR.exists) UPDATES_DIR.delete();
  } catch {
    // Android can reclaim the cache folder at any time anyway.
  }
}

/**
 * Downloads the APK with progress, then checks its SHA-256. A mismatch or a
 * failure deletes the file. `signal` cancels the download.
 */
export async function downloadUpdate(release: LatestRelease, onProgress: (fraction: number) => void, signal: AbortSignal): Promise<File> {
  removeDownloads();
  UPDATES_DIR.create({ intermediates: true, idempotent: true });
  const destination = new File(UPDATES_DIR, `trace-${release.build}.apk`);
  try {
    const file = await File.downloadFileAsync(release.url, destination, {
      idempotent: true,
      signal,
      onProgress: ({ bytesWritten, totalBytes }) => {
        const total = totalBytes > 0 ? totalBytes : release.size;
        if (total > 0) onProgress(Math.min(1, bytesWritten / total));
      },
    });
    if (release.sha256) {
      const digest = toHex(await Crypto.digest(Crypto.CryptoDigestAlgorithm.SHA256, await file.arrayBuffer()));
      if (digest !== release.sha256) throw new UpdateError("checksum", "The download didn't match the release, so it wasn't installed.");
    }
    return file;
  } catch (error) {
    removeDownloads();
    throw error;
  }
}

/** Opens Android's "Install unknown apps" page for Trace. */
export async function openInstallPermission() {
  await IntentLauncher.startActivityAsync(IntentLauncher.ActivityAction.MANAGE_UNKNOWN_APP_SOURCES, {
    data: `package:${Application.applicationId}`,
  });
}

/** Hands the verified APK to Android's installer, which asks the person to confirm. */
export async function installUpdate(file: File) {
  const contentUri = await getContentUriAsync(file.uri);
  await IntentLauncher.startActivityAsync("android.intent.action.VIEW", {
    data: contentUri,
    type: "application/vnd.android.package-archive",
    flags: FLAG_GRANT_READ_URI_PERMISSION | FLAG_ACTIVITY_NEW_TASK,
  });
}

export class UpdateError extends Error {
  constructor(
    readonly kind: "checksum",
    message: string,
  ) {
    super(message);
  }
}
