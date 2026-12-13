import { describe, expect, it } from "vitest";
import { barPercent, parseCustomSplit, splitAmounts, splitChoiceOf, splitLabel } from "./plan-split";

describe("splitChoiceOf", () => {
  it("is off with no split", () => expect(splitChoiceOf(null)).toBe("off"));
  it("matches a preset", () => expect(splitChoiceOf({ needs: 60, wants: 20, savings: 20 })).toBe("60/20/20"));
  it("is custom otherwise", () => expect(splitChoiceOf({ needs: 55, wants: 25, savings: 20 })).toBe("custom"));
});

describe("parseCustomSplit", () => {
  it("takes three whole percents adding up to 100", () => {
    expect(parseCustomSplit({ needs: "55", wants: " 25", savings: "20" })).toEqual({ ok: true, split: { needs: 55, wants: 25, savings: 20 } });
  });
  it("asks for every part", () => expect(parseCustomSplit({ needs: "50", wants: "", savings: "20" })).toMatchObject({ ok: false, error: "Enter a percent for needs, wants and savings." }));
  it("refuses decimals and signs", () => {
    expect(parseCustomSplit({ needs: "50.5", wants: "29.5", savings: "20" })).toMatchObject({ ok: false, error: "Use whole percents, like 50." });
    expect(parseCustomSplit({ needs: "-10", wants: "90", savings: "20" })).toMatchObject({ ok: false });
  });
  it("says what the parts add up to", () => expect(parseCustomSplit({ needs: "50", wants: "30", savings: "30" })).toMatchObject({ ok: false, error: "These add up to 110%. Make them add up to 100%." }));
  it("caps a part at 100", () => expect(parseCustomSplit({ needs: "150", wants: "0", savings: "0" })).toMatchObject({ ok: false, error: "Each part can be at most 100%." }));
});

describe("splitAmounts", () => {
  it("splits take-home pay by percent", () => {
    expect(splitAmounts(8_800_000, { needs: 50, wants: 30, savings: 20 })).toEqual({ needs: 4_400_000, wants: 2_640_000, savings: 1_760_000 });
  });
  it("gives the rounding to savings so the parts add up", () => {
    const parts = splitAmounts(100_001, { needs: 33, wants: 33, savings: 34 });
    expect(parts.needs + parts.wants + parts.savings).toBe(100_001);
  });
});

describe("barPercent", () => {
  it("is a whole percent of the target, capped at 100", () => {
    expect(barPercent(920_000, 2_640_000)).toBe(35);
    expect(barPercent(3_000_000, 2_640_000)).toBe(100);
  });
  it("is 0 with no target", () => expect(barPercent(500, 0)).toBe(0));
});

describe("splitLabel", () => {
  it("joins the percents", () => expect(splitLabel({ needs: 70, wants: 20, savings: 10 })).toBe("70/20/10"));
});
