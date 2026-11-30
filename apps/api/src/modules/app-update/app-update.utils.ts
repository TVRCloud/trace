/** The latest installable Android release, as the app needs it (ADR 0023). */
export type LatestRelease = {
  version: string;
  /** Android versionCode; the app compares this, not the version name. */
  build: number;
  notes: string;
  size: number;
  /** Lowercase hex SHA-256 of the APK, when GitHub reports it. */
  sha256: string | null;
  url: string;
  publishedAt: string;
};

type GitHubAsset = { name?: unknown; size?: unknown; browser_download_url?: unknown; digest?: unknown };
type GitHubRelease = { tag_name?: unknown; draft?: unknown; prerelease?: unknown; body?: unknown; published_at?: unknown; assets?: unknown };

/** Release assets the Android workflow attaches: trace-<version>-<versionCode>.apk. */
const APK = /^trace-(\d+\.\d+\.\d+)-(\d+)\.apk$/;
const SHA256 = /^sha256:([0-9a-f]{64})$/;
const NOTES_MAX = 4000;

/**
 * GitHub's release list (newest first) into the newest release that carries an APK. A release without one (a web-only
 * or API-only change builds no app) is skipped, so a phone is still offered the newest APK that exists rather than
 * being told "up to date" because the very latest release has none. Only the first few are looked at.
 */
export function newestInstallableRelease(json: unknown, look = 20): LatestRelease | null {
  if (!Array.isArray(json)) return null;
  for (const release of json.slice(0, look)) {
    const found = parseLatestRelease(release);
    if (found) return found;
  }
  return null;
}

/**
 * One GitHub release's JSON into what the app needs, or null when it
 * isn't an installable release (draft, prerelease, no APK, unexpected shape).
 * Only https download URLs on github.com are accepted.
 */
export function parseLatestRelease(json: unknown): LatestRelease | null {
  if (!json || typeof json !== "object") return null;
  const release = json as GitHubRelease;
  if (release.draft === true || release.prerelease === true || !Array.isArray(release.assets)) return null;
  for (const raw of release.assets as GitHubAsset[]) {
    const name = typeof raw.name === "string" ? raw.name : "";
    const match = APK.exec(name);
    const url = typeof raw.browser_download_url === "string" ? raw.browser_download_url : "";
    if (!match || !url.startsWith("https://github.com/")) continue;
    const digest = typeof raw.digest === "string" ? SHA256.exec(raw.digest) : null;
    return {
      version: match[1]!,
      build: Number(match[2]),
      notes: typeof release.body === "string" ? release.body.slice(0, NOTES_MAX) : "",
      size: typeof raw.size === "number" ? raw.size : 0,
      sha256: digest ? digest[1]! : null,
      url,
      publishedAt: typeof release.published_at === "string" ? release.published_at : "",
    };
  }
  return null;
}
