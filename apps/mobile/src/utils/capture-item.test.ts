import { describe, expect, it } from "vitest";
import { toCaptureItem } from "./capture-item";

const msg = (text: string, sender = "VM-HDFCBK-S") => ({
  id: "0195f3a0-0000-7000-8000-000000000001",
  channel: "sms" as const,
  sender,
  packageName: null,
  text,
  hash: "a".repeat(64),
  receivedAt: Date.UTC(2026, 10, 28, 6, 30),
});

describe("toCaptureItem", () => {
  it("sends a debit as parsed money, never the text", () => {
    const item = toCaptureItem(msg("Rs.250.00 debited from A/c XX1234 on 28-11-26 to VPA swiggy@icici. UPI Ref 123456789012. Not you? Call 18002586161"));
    expect(item?.parse).toMatchObject({ kind: "money", type: "expense", amount: 25_000, currency: "INR", last4: "1234" });
    expect(JSON.stringify(item)).not.toContain("debited");
    expect(item?.localDate).toMatch(/^\d{4}-\d{2}-\d{2}$/);
  });

  it("drops OTP messages", () => {
    expect(toCaptureItem(msg("123456 is your OTP for login. Do not share it with anyone."))).toBeNull();
  });
});
