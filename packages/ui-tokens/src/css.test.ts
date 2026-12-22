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
      ["ink2 on card2", c.ink2, c.card2],
      ["ink3 on card2", c.ink3, c.card2],
      ["amber on card", c.amber, c.card],
      ["amber on card2", c.amber, c.card2],
      ["ink3 on plan wash start", c.ink3, c.heroPlanStart],
      ["ink3 on plan wash end", c.ink3, c.heroPlanEnd],
      ["link on bg", c.link, c.bg],
      ["link on card", c.link, c.card],
      ["link on card2", c.link, c.card2],
      ["onPrimary on primary", c.onPrimary, c.primary],
      ["income on card", c.income, c.card],
      ["expense on card", c.expense, c.card],
      ["onToast on toast", c.onToast, c.toast],
      ["onHero on hero", c.onHero, c.hero],
      ["onWarningSurface on warningSurface", c.onWarningSurface, c.warningSurface],
      // The hero card, on both ends of its surface.
      ...[c.heroSurface, c.heroSurface2].flatMap((s, i): [string, string, string][] => [
        [`heroInk on heroSurface stop ${i + 1}`, c.heroInk, s],
        [`heroInk2 on heroSurface stop ${i + 1}`, c.heroInk2, s],
        [`ink3 on heroSurface stop ${i + 1}`, c.ink3, s],
        [`income on heroSurface stop ${i + 1}`, c.income, s],
        [`expense on heroSurface stop ${i + 1}`, c.expense, s],
      ]),
    ];
    for (const [name, fg, bg] of pairs) {
      it(`${theme}: ${name}`, () => {
        expect(contrast(fg, bg)).toBeGreaterThanOrEqual(4.5);
      });
    }
  }
});

// Apple HIG, Dark Mode › Dark Mode colors: aim for 7:1 for small custom text.
describe("hero card secondary text reaches 7:1", () => {
  for (const theme of ["light", "dark"] as const) {
    const c = colors[theme];
    it(theme, () => {
      for (const s of [c.heroSurface, c.heroSurface2]) expect(contrast(c.heroInk2, s)).toBeGreaterThanOrEqual(7);
    });
  }
});

// The tinted Home and Plan washes: link text 4.5:1 and secondary text 7:1 on both stops.
describe("hero washes keep text readable", () => {
  for (const theme of ["light", "dark"] as const) {
    const c = colors[theme];
    const washes = {
      home: [c.heroHomeStart, c.heroHomeEnd, c.heroHomeLink],
      plan: [c.heroPlanStart, c.heroPlanEnd, c.heroPlanLink],
    } as const;
    for (const [name, [start, end, link]] of Object.entries(washes)) {
      for (const [stopName, stop] of [["start", start], ["end", end]] as const) {
        it(`${theme}: ${name} link on ${stopName}`, () => {
          expect(contrast(link, stop)).toBeGreaterThanOrEqual(4.5);
        });
        it(`${theme}: ${name} heroInk2 on ${stopName} (7:1)`, () => {
          expect(contrast(c.heroInk2, stop)).toBeGreaterThanOrEqual(7);
        });
        it(`${theme}: ${name} heroInk on ${stopName} (7:1)`, () => {
          expect(contrast(c.heroInk, stop)).toBeGreaterThanOrEqual(7);
        });
      }
    }
  }
});

// Graphics that carry data (day bars) need 3:1 against the surface (WCAG 1.4.11).
describe("hero day bars read against the hero surface", () => {
  for (const theme of ["light", "dark"] as const) {
    const c = colors[theme];
    it(theme, () => {
      for (const s of [c.heroSurface, c.heroSurface2]) {
        expect(contrast(c.heroBar, s)).toBeGreaterThanOrEqual(3);
        expect(contrast(c.hero, s)).toBeGreaterThanOrEqual(3);
      }
    });
  }
});

// Bars drawn on the washes need 3:1 on both stops too.
describe("hero day bars read against the wash stops", () => {
  for (const theme of ["light", "dark"] as const) {
    const c = colors[theme];
    it(theme, () => {
      for (const s of [c.heroHomeStart, c.heroHomeEnd]) {
        expect(contrast(c.heroHomeBar, s)).toBeGreaterThanOrEqual(3);
        expect(contrast(c.heroHomeToday, s)).toBeGreaterThanOrEqual(3);
      }
      for (const s of [c.heroPlanStart, c.heroPlanEnd]) expect(contrast(c.heroPlanBar, s)).toBeGreaterThanOrEqual(3);
    });
  }
});

// The Wants colour fills split bars and chart segments: 3:1 on every surface it is drawn on (WCAG 1.4.11).
describe("wants colour reads against every surface (3:1)", () => {
  for (const theme of ["light", "dark"] as const) {
    const c = colors[theme];
    for (const surface of ["bg", "card", "card2", "heroSurface", "heroSurface2", "heroPlanStart", "heroPlanEnd"] as const) {
      it(`${theme}: want on ${surface}`, () => {
        expect(contrast(c.want, c[surface])).toBeGreaterThanOrEqual(3);
      });
    }
  }
});

// Field outlines are the edge of a control: 3:1 on every surface a field sits on (WCAG 1.4.11).
describe("field borders read against every surface (3:1)", () => {
  for (const theme of ["light", "dark"] as const) {
    const c = colors[theme];
    for (const role of ["fieldBorder", "fieldFocus", "fieldError"] as const) {
      for (const surface of ["bg", "card", "card2"] as const) {
        it(`${theme}: ${role} on ${surface}`, () => {
          expect(contrast(c[role], c[surface])).toBeGreaterThanOrEqual(3);
        });
      }
    }
  }
});

describe("card faces keep white text readable", () => {
  const faces = { ...cardFaces.type, ...cardFaces.network };
  for (const [name, stops] of Object.entries(faces)) {
    it(name, () => {
      for (const stop of stops) expect(contrast(fixed.white, stop)).toBeGreaterThanOrEqual(4.5);
    });
  }
});

describe("grey text levels", () => {
  it("light ink3 reads lighter than ink2", () => {
    expect(luminance(colors.light.ink3)).toBeGreaterThan(luminance(colors.light.ink2));
  });
});

// Home redesign: text on the ember tile and card face, and on the sidebar panel and the wells.
describe("home redesign surfaces keep text readable (4.5:1)", () => {
  for (const theme of ["light", "dark"] as const) {
    const c = colors[theme];
    const pairs: [string, string, string][] = [
      ...([c.emberStart, c.hero, c.emberEnd] as const).map((s, i): [string, string, string] => [`onHero on ember stop ${i + 1}`, c.onHero, s]),
      ...([c.faceDarkStart, c.faceDarkMid, c.faceDarkEnd] as const).map((s, i): [string, string, string] => [`onFaceDark on dark face stop ${i + 1}`, c.onFaceDark, s]),
      ...([c.faceLightStart, c.faceLightEnd] as const).map((s, i): [string, string, string] => [`onFaceLight on light face stop ${i + 1}`, c.onFaceLight, s]),
      ["ink on sidebarSurface", c.ink, c.sidebarSurface],
      ["ink2 on sidebarSurface", c.ink2, c.sidebarSurface],
      ["ink3 on sidebarSurface", c.ink3, c.sidebarSurface],
      ["link on sidebarSurface", c.link, c.sidebarSurface],
      ["ink on well", c.ink, c.well],
      ["ink2 on well", c.ink2, c.well],
      ["ink3 on well", c.ink3, c.well],
      ["link on well", c.link, c.well],
      ["amber on well", c.amber, c.well],
      ["income on well", c.income, c.well],
      ["expense on well", c.expense, c.well],
      ["ink on reviewGlow", c.ink, c.reviewGlow],
      ["ink2 on reviewGlow", c.ink2, c.reviewGlow],
      ["ink3 on card", c.ink3, c.card],
    ];
    for (const [name, fg, bg] of pairs) {
      it(`${theme}: ${name}`, () => {
        expect(contrast(fg, bg)).toBeGreaterThanOrEqual(4.5);
      });
    }
    // Graphics that carry data need 3:1: the lit ember bar and the donut's "Other" slice on the card.
    // Every fill the Home redesign draws on a panel is told apart from the panel at 3:1 (WCAG 1.4.11).
    for (const [name, fill] of [
      ["emberStart", c.emberStart],
      ["emberEnd", c.emberEnd],
      ["faceLightStart", c.faceLightStart],
      ["faceLightEnd", c.faceLightEnd],
      ["chartSpent", c.chartSpent],
      ["chartKept", c.chartKept],
      ["chartOther", c.chartOther],
    ] as const) {
      it(`${theme}: ${name} on card (3:1)`, () => {
        expect(contrast(fill, c.card)).toBeGreaterThanOrEqual(3);
      });
    }
    it(`${theme}: ember fill on card (3:1)`, () => {
      expect(contrast(c.hero, c.card)).toBeGreaterThanOrEqual(3);
      expect(contrast(c.ink, c.card)).toBeGreaterThanOrEqual(3);
    });
  }
});
