import { describe, expect, it } from "vitest";
import { INSTITUTIONS, guessInstitution, institutionById } from "./institutions";

describe("institutions", () => {
  it("has unique ids", () => {
    expect(new Set(INSTITUTIONS.map((i) => i.id)).size).toBe(INSTITUTIONS.length);
  });
  it("guesses from a name, whole words only", () => {
    expect(guessInstitution("HDFC Regalia Gold")).toBe("hdfc");
    expect(guessInstitution("SBI Cashback")).toBe("sbi");
    expect(guessInstitution("Bank of India savings")).toBe("boi");
    expect(guessInstitution("Indian Overseas Bank")).toBe("iob");
    expect(guessInstitution("Wallet")).toBeNull();
    expect(guessInstitution("Axiscard")).toBeNull();
  });
  it("looks up by id", () => {
    expect(institutionById("icici")?.short).toBe("ICICI");
    expect(institutionById(null)).toBeNull();
    expect(institutionById("nope")).toBeNull();
  });
});
