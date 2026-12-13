import { describe, expect, it } from "vitest";
import { outlineParts } from "./outline-parts";

describe("outlineParts", () => {
  it("marks {w}, {amt} and runs of 9 as masked parts", () => {
    expect(outlineParts("Rs {amt} sent to {w} on 99-99")).toEqual([
      { text: "Rs ", token: false },
      { text: "{amt}", token: true },
      { text: " sent to ", token: false },
      { text: "{w}", token: true },
      { text: " on ", token: false },
      { text: "99", token: true },
      { text: "-", token: false },
      { text: "99", token: true },
    ]);
  });

  it("returns one plain part when nothing is masked, and none for an empty outline", () => {
    expect(outlineParts("Mandate created")).toEqual([{ text: "Mandate created", token: false }]);
    expect(outlineParts("")).toEqual([]);
  });
});
