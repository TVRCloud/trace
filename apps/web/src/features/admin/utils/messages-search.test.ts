import { describe, expect, it } from "vitest";
import { parseMessagesSearch } from "./messages-search";

describe("parseMessagesSearch", () => {
  it("keeps an email", () => {
    expect(parseMessagesSearch({ to: " asha@example.com " })).toEqual({ to: "asha@example.com" });
  });
  it.each([[{}], [{ to: 5 }], [{ to: "" }], [{ to: "no-at-sign" }], [{ to: `${"a".repeat(260)}@x.com` }], [{ to: ["a@b.co"] }]])("drops %j", (search) => {
    expect(parseMessagesSearch(search)).toEqual({});
  });
  it("keeps the queue tab and a plain message id, and drops the rest", () => {
    expect(parseMessagesSearch({ tab: "queue", id: "0190-abc_1" })).toEqual({ tab: "queue", id: "0190-abc_1" });
    expect(parseMessagesSearch({ tab: "sent" })).toEqual({});
    expect(parseMessagesSearch({ tab: "other", id: "a b" })).toEqual({});
    expect(parseMessagesSearch({ id: "x".repeat(200) })).toEqual({});
  });
});
