import { describe, expect, it } from "vitest";
import { signOutQuestion, stillWaitingText } from "./sign-out-waiting";

describe("sign-out question", () => {
  it("counts the waiting entries", () => {
    expect(signOutQuestion(1)).toBe("1 entry hasn't been sent. Sign out anyway?");
    expect(signOutQuestion(3)).toBe("3 entries haven't been sent. Sign out anyway?");
  });
  it("says what is left after Send now", () => {
    expect(stillWaitingText(1)).toContain("1 entry is still waiting");
    expect(stillWaitingText(2)).toContain("2 entries are still waiting");
  });
});
