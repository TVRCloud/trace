import { describe, expect, it } from "vitest";
import { newestInstallableRelease, parseLatestRelease, releaseHeadline, releaseHighlights } from "./app-update.utils";

const sha = "a".repeat(64);
const release = (assets: unknown[], extra: Record<string, unknown> = {}) => ({
  tag_name: "v0.7.0",
  body: "What's new",
  published_at: "2026-11-28T12:00:00Z",
  assets,
  ...extra,
});
const apk = { name: "trace-0.7.0-12.apk", size: 1000, browser_download_url: "https://github.com/TVRCloud/trace/releases/download/v0.7.0/trace-0.7.0-12.apk", digest: `sha256:${sha}` };

describe("parseLatestRelease", () => {
  it("reads version, build, size and fingerprint from the APK asset", () => {
    expect(parseLatestRelease(release([{ name: "notes.txt" }, apk]))).toEqual({
      version: "0.7.0",
      build: 12,
      notes: "What's new",
      headline: "",
      highlights: [],
      moreCount: 0,
      size: 1000,
      sha256: sha,
      url: apk.browser_download_url,
      publishedAt: "2026-11-28T12:00:00Z",
    });
  });

  it("ignores drafts, prereleases, releases without an APK and odd shapes", () => {
    expect(parseLatestRelease(release([apk], { draft: true }))).toBeNull();
    expect(parseLatestRelease(release([apk], { prerelease: true }))).toBeNull();
    expect(parseLatestRelease(release([{ name: "trace.apk", browser_download_url: apk.browser_download_url }]))).toBeNull();
    expect(parseLatestRelease(null)).toBeNull();
    expect(parseLatestRelease({ message: "Not Found" })).toBeNull();
  });

  it("only accepts github.com download links and well-formed fingerprints", () => {
    expect(parseLatestRelease(release([{ ...apk, browser_download_url: "http://evil.example/x.apk" }]))).toBeNull();
    expect(parseLatestRelease(release([{ ...apk, digest: "md5:abc" }]))?.sha256).toBeNull();
  });
});

describe("newestInstallableRelease", () => {
  const webOnly = (tag: string) => ({ tag_name: tag, body: "", published_at: "2026-11-30T12:00:00Z", assets: [{ name: "notes.txt" }] });

  it("skips newer releases that carry no APK and offers the newest one that has one", () => {
    const list = [webOnly("v0.9.0"), webOnly("v0.8.0"), release([apk]), release([{ ...apk, name: "trace-0.6.0-9.apk" }], { tag_name: "v0.6.0" })];
    expect(newestInstallableRelease(list)?.build).toBe(12);
  });

  it("answers null when no recent release has an APK, or the answer is not a list", () => {
    expect(newestInstallableRelease([webOnly("v1.0.0"), webOnly("v0.9.0")])).toBeNull();
    expect(newestInstallableRelease({ message: "rate limited" })).toBeNull();
    expect(newestInstallableRelease([])).toBeNull();
  });

  it("ignores drafts and prereleases in the list", () => {
    expect(newestInstallableRelease([release([apk], { draft: true }), release([apk], { prerelease: true })])).toBeNull();
  });
});

const body = [
  "## [0.27.0](https://github.com/TVRCloud/trace/compare/v0.26.1...v0.27.0) (2026-12-13)",
  "",
  "### Features",
  "",
  "* **api:** admin audit filters, throttled user-list audit, stable paging ([4e3d58f](https://github.com/TVRCloud/trace/commit/4e3d58ff7f82004bcf994bbc2d19d09c6fd9ef93))",
  "* **mobile:** tinted Home and Plan top cards ([0db00f3](https://github.com/TVRCloud/trace/commit/0db00f30da4d656bbdbe6cee1701ce9775a3beaa))",
  "* add [export](https://example.com/x) to CSV (#12) ([97df8da](https://github.com/TVRCloud/trace/commit/97df8da83a58c3ebd3ccaca333808e3f9fffd865))",
  "",
  "### Bug fixes",
  "",
  "* **mobile:** remove Send a test, and fix the inverted offline check ([662cedb](https://github.com/TVRCloud/trace/commit/662cedbbafa2434c51bea4e21d24231dc1942f55))",
  "* **ci:** pin the runner ([1111111](https://github.com/TVRCloud/trace/commit/1111111))",
  "",
  "### Chores",
  "",
  "* **web:** lockfile for cmdk ([d1a848b](https://github.com/TVRCloud/trace/commit/d1a848b3ebe12a3909f6ce4454180c501b2cfd0f))",
  "",
  "### CI",
  "",
  "* name releases after the ship ([68e4da9](https://github.com/TVRCloud/trace/commit/68e4da976e8a5b6a3191c15378fca26ff4bd7922))",
  "",
].join("\n");

describe("releaseHighlights", () => {
  it("keeps cleaned Features and Bug fixes, skips internal work, and counts the rest", () => {
    expect(releaseHighlights(body)).toEqual({
      highlights: [
        "Admin audit filters, throttled user-list audit, stable paging",
        "Tinted Home and Plan top cards",
        "Add export to CSV",
        "Remove Send a test, and fix the inverted offline check",
      ],
      moreCount: 3,
    });
  });

  it("shows at most 5 and counts the others", () => {
    const many = `### Features\n\n${Array.from({ length: 8 }, (_, i) => `* thing ${i}`).join("\n")}\n`;
    const out = releaseHighlights(many);
    expect(out.highlights).toHaveLength(5);
    expect(out.moreCount).toBe(3);
  });

  it("is empty for no body or no bullets", () => {
    expect(releaseHighlights(undefined)).toEqual({ highlights: [], moreCount: 0 });
    expect(releaseHighlights("Faster Home.")).toEqual({ highlights: [], moreCount: 0 });
  });
});

describe("releaseHeadline", () => {
  it("takes the text after the version", () => {
    expect(releaseHeadline("Trace v0.27.0: Admin console redesign, pushes every minute")).toBe("Admin console redesign, pushes every minute");
  });
  it("is empty for a plain or missing name", () => {
    expect(releaseHeadline("v0.27.0")).toBe("");
    expect(releaseHeadline("Trace v0.27.0")).toBe("");
    expect(releaseHeadline(null)).toBe("");
  });
  it("flows into the parsed release", () => {
    const parsed = parseLatestRelease(release([apk], { name: "Trace v0.7.0: Faster Home", body }));
    expect(parsed?.headline).toBe("Faster Home");
    expect(parsed?.highlights).toHaveLength(4);
    expect(parsed?.moreCount).toBe(3);
  });
});
