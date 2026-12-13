import { describe, expect, it } from "vitest";
import { auditActors, auditDetails, auditSummary, auditTitle, lastChanger } from "./audit-entries";

const actor = { id: "a1", name: "Asha" };
const change = { action: "config.change", target: "screenshots_allowed", before: true, after: false, actor, createdAt: 10 };
const send = { action: "announcement.send", target: "m1", before: null, after: { title: "Hello", audience: "all", recipients: 240, urgent: true }, actor: null, createdAt: 5 };

describe("audit entries", () => {
  it("titles and summarises", () => {
    expect(auditTitle(change)).toBe("Changed Allow screenshots in the app");
    expect(auditSummary(change)).toBe("Allowed to Blocked");
    expect(auditTitle(send)).toBe("Sent “Hello”");
    expect(auditSummary(send)).toBe("Everyone, 240 people, urgent");
  });
  it("shows before and after as rows", () => {
    expect(auditDetails(change)).toEqual({ before: [{ label: "Value", value: "Allowed" }], after: [{ label: "Value", value: "Blocked" }] });
    expect(auditDetails(send).after.map((r) => r.label)).toEqual(["Title", "Audience", "Recipients", "Urgent"]);
  });
  it("never shows a secret-looking field", () => {
    const rows = auditDetails({ ...send, after: { title: "x", password: "hunter2", apiKey: "k", sessionToken: "t" } }).after;
    expect(rows).toEqual([{ label: "Title", value: "x" }]);
  });
  it("lists actors once and finds the last changer", () => {
    expect(auditActors([change, change, send])).toEqual([actor]);
    expect(lastChanger([send, change], "screenshots_allowed")).toEqual({ name: "Asha", at: 10 });
    expect(lastChanger([send], "screenshots_allowed")).toBeNull();
  });
});
