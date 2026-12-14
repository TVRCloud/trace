/** The latest installable Android release, as the app needs it (ADR 0023). */
export type LatestRelease = {
  version: string;
  /** Android versionCode; the app compares this, not the version name. */
  build: number;
  notes: string;
  /** The ship's headline (the release name after "Trace vX.Y.Z: "), or "". */
  headline: string;
  /** Up to 5 plain-language Features and Bug fixes bullets from the notes. */
  highlights: string[];
  /** How many more bullets the notes hold, across every section, than `highlights` shows. */
  moreCount: number;
  size: number;
  /** Lowercase hex SHA-256 of the APK, when GitHub reports it. */
  sha256: string | null;
  url: string;
  publishedAt: string;
};

type GitHubAsset = { name?: unknown; size?: unknown; browser_download_url?: unknown; digest?: unknown };
type GitHubRelease = { tag_name?: unknown; name?: unknown; draft?: unknown; prerelease?: unknown; body?: unknown; published_at?: unknown; assets?: unknown };

/** Release assets the Android workflow attaches: trace-<version>-<versionCode>.apk. */
const APK = /^trace-(\d+\.\d+\.\d+)-(\d+)\.apk$/;
const SHA256 = /^sha256:([0-9a-f]{64})$/;
const NOTES_MAX = 4000;
const HIGHLIGHTS_MAX = 5;
const HIGHLIGHT_LEN = 160;
const HEADLINE_LEN = 120;
/** Only these changelog sections are shown as highlights. */
const HIGHLIGHT_SECTIONS = new Set(["features", "bug fixes"]);
/** Bullet scopes that are never user-visible. */
const INTERNAL_SCOPES = new Set(["ci", "test", "tests", "docs", "chore", "build", "deps"]);
const INTERNAL_WORDS = /\b(lockfile|eslint|prettier|tsconfig|typecheck|refactor)\b/i;

/** "Trace v0.27.0: Admin console redesign" into "Admin console redesign" ("" when the name has no headline). */
export function releaseHeadline(name: unknown): string {
  if (typeof name !== "string") return "";
  const match = /^Trace v\d+\.\d+\.\d+:\s*(.+)$/.exec(name.trim());
  return match ? match[1]!.trim().slice(0, HEADLINE_LEN) : "";
}

/**
 * A semantic-release body into the few bullets a person cares about: Features and Bug fixes only, cleaned of scopes,
 * links, commit hashes and PR refs, internal work skipped. `moreCount` is every other bullet in the body.
 */
export function releaseHighlights(body: unknown): { highlights: string[]; moreCount: number } {
  if (typeof body !== "string") return { highlights: [], moreCount: 0 };
  let section = "";
  let total = 0;
  const highlights: string[] = [];
  for (const line of body.slice(0, 20000).split(/\r?\n/)) {
    const heading = /^#{2,3}\s+(.+?)\s*$/.exec(line);
    if (heading) {
      section = heading[1]!.toLowerCase();
      continue;
    }
    const bullet = /^\s*[*-]\s+(.+)$/.exec(line);
    if (!bullet || section === "" || /^\[?\d+\.\d+\.\d+/.test(section)) continue;
    total += 1;
    if (!HIGHLIGHT_SECTIONS.has(section) || highlights.length >= HIGHLIGHTS_MAX) continue;
    const text = cleanBullet(bullet[1]!);
    if (text) highlights.push(text);
  }
  return { highlights, moreCount: total - highlights.length };
}

/** One changelog bullet into a sentence for people, or "" when it is internal work. */
function cleanBullet(raw: string): string {
  let text = raw.trim();
  const scope = /^\*\*([^*:]+):\*\*\s*/.exec(text);
  if (scope) {
    if (INTERNAL_SCOPES.has(scope[1]!.trim().toLowerCase())) return "";
    text = text.slice(scope[0].length);
  }
  text = text
    .replace(/\s*\(\[[0-9a-f]{7,40}\]\([^)]*\)\)/gi, "") // ([abc1234](url))
    .replace(/\s*\(?\[#\d+\]\([^)]*\)\)?/g, "") // ([#12](url))
    .replace(/\s*\(#\d+\)\s*$/, "") // (#12)
    .replace(/\[([^\]]+)\]\([^)]*\)/g, "$1") // [text](url)
    .replace(/\s+/g, " ")
    .trim();
  if (!text || INTERNAL_WORDS.test(text)) return "";
  text = text.charAt(0).toUpperCase() + text.slice(1);
  return text.length > HIGHLIGHT_LEN ? `${text.slice(0, HIGHLIGHT_LEN - 1).trimEnd()}…` : text;
}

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
    const { highlights, moreCount } = releaseHighlights(release.body);
    return {
      version: match[1]!,
      build: Number(match[2]),
      notes: typeof release.body === "string" ? release.body.slice(0, NOTES_MAX) : "",
      headline: releaseHeadline(release.name),
      highlights,
      moreCount,
      size: typeof raw.size === "number" ? raw.size : 0,
      sha256: digest ? digest[1]! : null,
      url,
      publishedAt: typeof release.published_at === "string" ? release.published_at : "",
    };
  }
  return null;
}
