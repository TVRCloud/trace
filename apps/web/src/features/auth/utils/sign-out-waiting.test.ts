import { describe, expect, it } from "vitest";
import { signOutQuestion, stillWaitingText } from "./sign-out-waiting";

describe("sign-out question", () => {
  it("counts the waiting saves", () => {
    expect(signOutQuestion(1)).toBe("1 save hasn't been sent. Sign out anyway?");
    expect(signOutQuestion(3)).toBe("3 saves haven't been sent. Sign out anyway?");
  });
  it("says what is left after Send now", () => {
    expect(stillWaitingText(1)).toContain("1 save is still waiting");
    expect(stillWaitingText(2)).toContain("2 saves are still waiting");
  });
});
