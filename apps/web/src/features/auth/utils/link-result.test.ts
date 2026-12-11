import { describe, expect, it } from "vitest";
import { isLinkProblem, resetToken, verifyResult } from "./link-result";

describe("verifyResult", () => {
  it("no error means verified", () => {
    expect(verifyResult(undefined)).toBe("verified");
    expect(verifyResult("")).toBe("verified");
  });

  it("an old link is expired; anything else is invalid", () => {
    expect(verifyResult("TOKEN_EXPIRED")).toBe("expired");
    expect(verifyResult("INVALID_TOKEN")).toBe("invalid");
    expect(verifyResult("USER_NOT_FOUND")).toBe("invalid");
    expect(verifyResult(42)).toBe("invalid");
  });
});

describe("resetToken", () => {
  it("accepts Better Auth's 24-character tokens", () => {
    expect(resetToken("AbCdEfGhIjKlMnOpQrStUvWx")).toBe("AbCdEfGhIjKlMnOpQrStUvWx");
  });

  it("rejects missing, short or odd tokens", () => {
    expect(resetToken(undefined)).toBeNull();
    expect(resetToken("")).toBeNull();
    expect(resetToken("short")).toBeNull();
    expect(resetToken("has spaces in it here")).toBeNull();
    expect(resetToken("<script>alert(1)</script>")).toBeNull();
    expect(resetToken(["a"])).toBeNull();
  });
});

describe("isLinkProblem", () => {
  it("is true for a wrong, used or old link only", () => {
    expect(isLinkProblem("INVALID_TOKEN")).toBe(true);
    expect(isLinkProblem("TOKEN_EXPIRED")).toBe(true);
    expect(isLinkProblem("PASSWORD_TOO_SHORT")).toBe(false);
    expect(isLinkProblem(undefined)).toBe(false);
  });
});
