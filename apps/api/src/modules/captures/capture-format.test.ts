import { describe, expect, it } from "vitest";
import { FORMAT_MAX, formatId, sanitizeFormat, sanitizeSender } from "./capture-format";

describe("sanitizeFormat", () => {
  it("collapses every digit run to 9 and keeps the words", () => {
    expect(sanitizeFormat("Rs {amt} debited from A/c XX1234 on 05-12-26. Avl bal {amt}")).toBe("Rs {amt} debited from A/c XX9 on 9-9-9. Avl bal {amt}");
  });
  it("is stable: a template already masked passes through unchanged", () => {
    const once = sanitizeFormat("Paid Rs 1,234.50 to Ravi 9876543210 ref 445566")!;
    expect(sanitizeFormat(once)).toBe(once);
  });
  it("removes emails", () => {
    const out = sanitizeFormat("Mail ravi.kumar@example.co.in for help")!;
    expect(out).toBe("Mail {email} for help");
    expect(out).not.toContain("ravi");
  });
  it("removes UPI ids", () => {
    expect(sanitizeFormat("Sent to ravi.k@okhdfcbank ok")).toBe("Sent to {upi} ok");
  });
  it("removes links, with or without a scheme", () => {
    expect(sanitizeFormat("Visit https://bank.example/pay?id=77 now")).toBe("Visit {url} now");
    expect(sanitizeFormat("Click www.bank.example/x or bit.ly/abc12")).toBe("Click {url} or {url}");
  });
  it("removes phone numbers in common spellings", () => {
    expect(sanitizeFormat("Call +91 98765 43210 now")).toBe("Call {phone} now");
    expect(sanitizeFormat("Call 098765-43210")).toBe("Call {phone}");
    expect(sanitizeFormat("Call 9876543210")).toBe("Call {phone}");
  });
  it("leaves no digit other than 9", () => {
    expect(sanitizeFormat("a 1 b 22 c 3.45 d 0")).toMatch(/^[^0-8]*$/);
  });
  it("collapses whitespace and trims", () => {
    expect(sanitizeFormat("  rs \n\t debited   to ")).toBe("rs debited to");
  });
  it("caps the length", () => {
    expect(sanitizeFormat("word ".repeat(300))!.length).toBeLessThanOrEqual(FORMAT_MAX);
  });
  it("returns null for nothing", () => {
    expect(sanitizeFormat(null)).toBeNull();
    expect(sanitizeFormat(undefined)).toBeNull();
    expect(sanitizeFormat("   ")).toBeNull();
  });
});

describe("formatId", () => {
  it("is a stable sha-256 hex of sender|format", async () => {
    const a = await formatId("HDFCBK", "x 9");
    expect(a).toMatch(/^[0-9a-f]{64}$/);
    expect(await formatId("HDFCBK", "x 9")).toBe(a);
  });
  it("differs by sender and by format", async () => {
    expect(await formatId("HDFCBK", "x 9")).not.toBe(await formatId("ICICIB", "x 9"));
    expect(await formatId("HDFCBK", "x 9")).not.toBe(await formatId("HDFCBK", "y 9"));
  });
  it("masks words in any script", () => {
    expect(sanitizeFormat("Rs 500 paid to राहुल कुमार via UPI")).toBe("Rs 9 paid to {w} via UPI");
  });
  it("masks names and free text with {w}, merging runs", () => {
    expect(sanitizeFormat("Rs 500 paid to RAHUL KUMAR SHARMA via UPI. Note: dinner at Rohan's")).toBe(
      "Rs 9 paid to {w} via UPI. {w}: {w} at {w}",
    );
  });
});

describe("sanitizeSender", () => {
  it("keeps bank sender ids and package names", () => {
    expect(sanitizeSender("VM-HDFCBK")).toBe("VM-HDFCBK");
    expect(sanitizeSender(null, "com.snapwork.hdfc")).toBe("com.snapwork.hdfc");
    expect(sanitizeSender("AD-ICICIT-S")).toBe("AD-ICICIT-S");
  });
  it("drops phone numbers and names", () => {
    expect(sanitizeSender("+919876543210")).toBe("{other}");
    expect(sanitizeSender("Rahul Kumar")).toBe("{other}");
    expect(sanitizeSender("rahul.kumar")).toBe("{other}");
    expect(sanitizeSender("Rahul")).toBe("{other}");
    expect(sanitizeSender(null)).toBe("unknown");
  });
});

describe("sanitizeFormat mandate notices", () => {
  it("keeps the mandate words and hides the merchant", () => {
    expect(sanitizeFormat("UPI-Mandate successfully created towards Netflix for Rs.199.00 -SBI")).toBe("UPI-Mandate successfully created towards {w} for Rs.9.9 -SBI");
  });
  it("splits e-mandate and auto-pay on the hyphen", () => {
    expect(sanitizeFormat("E-Mandate registered. Auto-Pay revoked")).toBe("E-Mandate registered. Auto-Pay revoked");
  });
});
