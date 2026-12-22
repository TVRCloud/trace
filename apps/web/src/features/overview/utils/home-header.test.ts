import { describe, expect, it } from "vitest";
import { greeting } from "./home-header";

describe("home header", () => {
  it("greets by the hour", () => {
    expect(greeting(0)).toBe("Good morning");
    expect(greeting(11)).toBe("Good morning");
    expect(greeting(12)).toBe("Good afternoon");
    expect(greeting(17)).toBe("Good evening");
  });
});
