import { describe, expect, it } from "vitest";
import { parseMessagesSearch } from "./messages-search";

describe("parseMessagesSearch", () => {
  it("keeps an email", () => {
    expect(parseMessagesSearch({ to: " asha@example.com " })).toEqual({ to: "asha@example.com" });
  });
  it.each([[{}], [{ to: 5 }], [{ to: "" }], [{ to: "no-at-sign" }], [{ to: `${"a".repeat(260)}@x.com` }], [{ to: ["a@b.co"] }]])("drops %j", (search) => {
    expect(parseMessagesSearch(search)).toEqual({});
  });
});
