import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { tokensCss } from "./css.ts";
import { cardFaces, colors, fixed } from "./index.ts";

describe("tokens.css", () => {
  it("is up to date with index.ts (run: pnpm --filter @trace/ui-tokens gen)", () => {
    expect(readFileSync(new URL("./tokens.css", import.meta.url), "utf8")).toBe(tokensCss());
  });
});

// WCAG 2.x contrast, as the original app's contrast_test.dart enforced.
function luminance(hex: string): number {
  const [r, g, b] = [1, 3, 5].map((i) => {
    const c = parseInt(hex.slice(i, i + 2), 16) / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r! + 0.7152 * g! + 0.0722 * b!;
}
function contrast(a: string, b: string): number {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi! + 0.05) / (lo! + 0.05);
}

describe("contrast (4.5:1 for text, both themes)", () => {
  for (const theme of ["light", "dark"] as const) {
    const c = colors[theme];
    const pairs: [string, string, string][] = [
      ["ink on bg", c.ink, c.bg],
      ["ink2 on bg", c.ink2, c.bg],
      ["ink2 on card", c.ink2, c.card],
      ["ink3 on card", c.ink3, c.card],
      ["link on bg", c.link, c.bg],
      ["link on card", c.link, c.card],
      ["link on card2", c.link, c.card2],
      ["onPrimary on primary", c.onPrimary, c.primary],
      ["income on card", c.income, c.card],
      ["expense on card", c.expense, c.card],
      ["onToast on toast", c.onToast, c.toast],
      ["onWarningSurface on warningSurface", c.onWarningSurface, c.warningSurface],
    ];
    for (const [name, fg, bg] of pairs) {
      it(`${theme}: ${name}`, () => {
        expect(contrast(fg, bg)).toBeGreaterThanOrEqual(4.5);
      });
    }
  }
});

describe("avatarGradientFor", () => {
  it("picks the same pair for the same name", async () => {
    const { avatarGradientFor } = await import("./index.ts");
    expect(avatarGradientFor("Asha")).toEqual(avatarGradientFor("Asha"));
    expect(avatarGradientFor("")).toHaveLength(2);
  });
});

describe("card faces keep white text readable", () => {
  const faces = { ...cardFaces.type, ...cardFaces.network };
  for (const [name, stops] of Object.entries(faces)) {
    it(name, () => {
      for (const stop of stops) expect(contrast(fixed.white, stop)).toBeGreaterThanOrEqual(4.5);
    });
  }
});
