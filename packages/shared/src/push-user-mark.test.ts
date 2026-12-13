import { describe, expect, it } from "vitest";
import golden from "./push-user-mark-golden.json";
import { pushUserMark } from "./push-user-mark";

describe("pushUserMark", () => {
  for (const { userId, mark } of golden.cases) {
    it(`marks ${userId}`, async () => {
      expect(await pushUserMark(userId)).toBe(mark);
    });
  }

  it("is 16 lowercase hex characters and differs between people", async () => {
    const a = await pushUserMark("a");
    expect(a).toMatch(/^[0-9a-f]{16}$/);
    expect(await pushUserMark("b")).not.toBe(a);
  });
});
