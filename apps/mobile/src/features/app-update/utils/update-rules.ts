/** How often the app checks for an update on its own. */
export const CHECK_EVERY_MS = 12 * 60 * 60 * 1000;

/** The release is newer when its versionCode is higher (version names aren't compared). */
export function isNewerBuild(latest: number, current: number): boolean {
  return Number.isInteger(latest) && Number.isInteger(current) && latest > current;
}

/** An automatic check runs when there was none yet, or the last one is older than CHECK_EVERY_MS. */
export function isCheckDue(lastCheckedAt: number | null, now: number): boolean {
  return lastCheckedAt === null || now - lastCheckedAt >= CHECK_EVERY_MS || now < lastCheckedAt;
}

/** The banner shows for a newer build unless the person said "Not now" to this build (or a newer one). */
export function shouldOffer(latest: number, current: number, dismissedBuild: number | null): boolean {
  return isNewerBuild(latest, current) && (dismissedBuild === null || latest > dismissedBuild);
}

/** "48.2 MB" style size for the sheet. */
export function formatSize(bytes: number): string {
  if (!bytes || bytes < 0) return "";
  if (bytes < 1024 * 1024) return `${Math.max(1, Math.round(bytes / 1024))} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

/** Lowercase hex of a digest. */
export function toHex(buffer: ArrayBuffer): string {
  return Array.from(new Uint8Array(buffer), (b) => b.toString(16).padStart(2, "0")).join("");
}
