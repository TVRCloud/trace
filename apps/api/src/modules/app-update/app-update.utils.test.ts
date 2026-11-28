import { describe, expect, it } from "vitest";
import { parseLatestRelease } from "./app-update.utils";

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
