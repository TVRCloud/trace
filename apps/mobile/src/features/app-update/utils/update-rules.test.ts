import { describe, expect, it } from "vitest";
import { CHECK_EVERY_MS, formatSize, isCheckDue, isNewerBuild, shouldOffer, toHex } from "./update-rules";

describe("update rules", () => {
  it("compares build numbers only", () => {
    expect(isNewerBuild(13, 12)).toBe(true);
    expect(isNewerBuild(12, 12)).toBe(false);
    expect(isNewerBuild(Number.NaN, 1)).toBe(false);
  });

  it("checks at most every 12 hours (and after a clock change)", () => {
    expect(isCheckDue(null, 1)).toBe(true);
    expect(isCheckDue(1000, 1000 + CHECK_EVERY_MS - 1)).toBe(false);
    expect(isCheckDue(1000, 1000 + CHECK_EVERY_MS)).toBe(true);
    expect(isCheckDue(5000, 1000)).toBe(true);
  });

  it("respects Not now until a newer build exists", () => {
    expect(shouldOffer(13, 12, null)).toBe(true);
    expect(shouldOffer(13, 12, 13)).toBe(false);
    expect(shouldOffer(14, 12, 13)).toBe(true);
    expect(shouldOffer(12, 12, null)).toBe(false);
  });

  it("formats sizes and digests", () => {
    expect(formatSize(50_660_000)).toBe("48.3 MB");
    expect(formatSize(2048)).toBe("2 KB");
    expect(formatSize(0)).toBe("");
    expect(toHex(new Uint8Array([0, 15, 255]).buffer)).toBe("000fff");
  });
});
