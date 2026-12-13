import { describe, expect, it } from "vitest";
import {
  type ComposeValues,
  MAX_PEOPLE,
  type Person,
  addPerson,
  audienceLabel,
  confirmCopy,
  countText,
  firstLine,
  linkLabel,
  peopleText,
  readPercent,
  readShare,
  previewText,
  removePerson,
  sentText,
  validateCompose,
} from "./announcement";

const asha: Person = { id: "u1", name: "Asha", email: "asha@example.com" };
const ok: ComposeValues = { title: "Hello", body: "A message", audience: "all", people: [] };

describe("counts and copy", () => {
  it("counts characters live", () => {
    expect(countText("abc", 80)).toBe("3 / 80");
  });
  it("says people or person", () => {
    expect(peopleText(1)).toBe("1 person");
    expect(peopleText(12)).toBe("12 people");
    expect(peopleText(1200)).toBe("1,200 people");
  });
  it("names the count in the confirm and the toast", () => {
    expect(confirmCopy("users", 12).title).toBe("Send to 12 people?");
    expect(confirmCopy("users", 1).title).toBe("Send to 1 person?");
    expect(confirmCopy("all", 240).title).toBe("Send to everyone (240 people)?");
    expect(sentText(12)).toBe("Sent to 12 people");
  });
  it("says when a message is urgent", () => {
    const copy = confirmCopy("users", 3, true);
    expect(copy.message).toContain("quiet hours");
    expect(copy.action).toBe("Send as urgent");
    expect(confirmCopy("users", 3).action).toBe("Send");
  });
});

describe("validateCompose", () => {
  it("passes a good message to everyone", () => {
    expect(validateCompose(ok, 240)).toEqual({});
  });
  it("asks for a title and a message", () => {
    expect(validateCompose({ ...ok, title: "  ", body: "" }, 5)).toEqual({ title: "Add a title.", body: "Write a message." });
  });
  it("limits title and message length", () => {
    expect(validateCompose({ ...ok, title: "x".repeat(81) }, 5).title).toMatch(/80/);
    expect(validateCompose({ ...ok, body: "x".repeat(301) }, 5).body).toMatch(/300/);
    expect(validateCompose({ ...ok, title: "x".repeat(80), body: "y".repeat(300) }, 5)).toEqual({});
  });
  it("needs plain text: no line breaks", () => {
    expect(validateCompose({ ...ok, body: "one\ntwo" }, 5).body).toMatch(/plain text/);
    expect(validateCompose({ ...ok, title: "a\tb" }, 5).title).toMatch(/plain text/);
  });
  it("needs at least one chosen person, at most 500", () => {
    expect(validateCompose({ ...ok, audience: "users" }, 5).people).toMatch(/at least one/);
    const many = Array.from({ length: MAX_PEOPLE + 1 }, (_, i) => ({ ...asha, id: `u${i}` }));
    expect(validateCompose({ ...ok, audience: "users", people: many }, 5).people).toMatch(/500/);
    expect(validateCompose({ ...ok, audience: "users", people: [asha] }, null)).toEqual({});
  });
  it("blocks Everyone while the count is unknown or zero", () => {
    expect(validateCompose(ok, null).people).toMatch(/Couldn't load/);
    expect(validateCompose(ok, 0).people).toMatch(/Nobody/);
  });
});

describe("preview and history text", () => {
  it("uses placeholders until typed", () => {
    expect(previewText("", " ")).toEqual({ title: "Your title", body: "Your message appears here." });
    expect(previewText(" Hi ", " Body ")).toEqual({ title: "Hi", body: "Body" });
  });
  it("takes the first non-empty line", () => {
    expect(firstLine("\n  first\nsecond")).toBe("first");
    expect(firstLine("")).toBe("");
  });
  it("labels audience and link", () => {
    expect(audienceLabel("all")).toBe("Everyone");
    expect(audienceLabel("users")).toBe("Chosen people");
    expect(linkLabel(null)).toBe("Inbox");
    expect(linkLabel("/notifications")).toBe("Inbox");
    expect(linkLabel("/elsewhere")).toBe("/elsewhere");
  });
});

describe("chosen people", () => {
  it("adds once and removes", () => {
    const one = addPerson([], asha);
    expect(addPerson(one, asha)).toBe(one);
    expect(removePerson(one, "u1")).toEqual([]);
  });
  it("stops at the maximum", () => {
    const full = Array.from({ length: MAX_PEOPLE }, (_, i) => ({ ...asha, id: `u${i}` }));
    expect(addPerson(full, { ...asha, id: "extra" })).toBe(full);
  });
});

describe("read share", () => {
  it("is a share of recipients, kept between 0 and 1", () => {
    expect(readShare(5, 20)).toBe(0.25);
    expect(readShare(30, 20)).toBe(1);
    expect(readShare(0, 0)).toBe(0);
    expect(readPercent(1, 3)).toBe("33%");
  });
});
