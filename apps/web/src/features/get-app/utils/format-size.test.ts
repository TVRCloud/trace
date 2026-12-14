import { describe, expect, it } from "vitest";
import { formatSize } from "./format-size";

describe("formatSize", () => {
  it.each([
    [512, "512 B"],
    [1024, "1 KB"],
    [1_572_864, "1.5 MB"],
    [31_457_280, "30 MB"],
    [1_288_490_189, "1.2 GB"],
  ])("%d is %s", (bytes, text) => {
    expect(formatSize(bytes)).toBe(text);
  });

  it.each([0, -5, Number.NaN, Number.POSITIVE_INFINITY])("%s gives an empty string", (bytes) => {
    expect(formatSize(bytes)).toBe("");
  });
});
