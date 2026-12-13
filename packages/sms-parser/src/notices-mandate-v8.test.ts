import { describe, expect, it } from "vitest";
import { type CaptureParse, parseCapture } from "./index";

// Parser v8: UPI-Mandate / AutoPay / e-mandate set-up, change, pause and revoke notices (SBI, HDFC, ICICI, Axis, Kotak,
// PhonePe, Paytm, Google Pay shapes) are notices, not money, even when they print the mandate's amount after the
// mandate word. A debit made under a mandate is still money. Invented names and digits only.
const AT = new Date("2026-12-05T06:30:00Z");
const SENDERS = ["VM-SBIUPI-S", "VM-HDFCBK-S", "AX-ICICIT-S", "AX-AXISBK-S", "JD-KOTAKB-S", undefined];

const kind = (p: CaptureParse) => p.kind;

describe("mandate set-up notices (v8)", () => {
  it.each([
    ["UPI-Mandate successfully created towards Streamly Media for Rs.199.00 -SBI", "created"],
    ["UPI-Mandate successfully registered towards Tunebox for Rs.299.00 -SBI", "created"],
    ["Your UPI-Mandate for Rs.199.00 is successfully created towards Streamly Media from A/c No: XXXXXXXX4417. Ref:123456789012 If not you, kindly call on 1800111109. -SBI", "created"],
    ["Your UPI-Mandate for Rs.299.00 is successfully registered towards Tunebox from A/c No: XXXXXXXX4417. Ref:123456789012 If not you, kindly call on 1800111109. -SBI", "created"],
    ["UPI-Mandate successfully cancelled towards Streamly Media for Rs.199.00 -SBI", "revoked"],
    ["UPI-Mandate successfully modified towards Streamly Media for Rs.249.00 -SBI", "modified"],
    ["Dear Customer, UPI Mandate of Rs 199.00 towards Streamly Media has been created. Ref 4455. -HDFC Bank", "created"],
    ["HDFC Bank: your UPI AutoPay mandate towards Tunebox for Rs 299 has been registered successfully.", "created"],
    ["ICICI Bank: UPI Autopay mandate for Rs.499.00 towards Gymora has been modified successfully. -ICICI Bank", "modified"],
    ["Axis Bank: your UPI mandate towards Gymora for Rs 499 is paused successfully.", "paused"],
    ["Your UPI Mandate for Rs 99.00 with Gymora is revoked. -Kotak Bank", "revoked"],
    ["Your UPI Mandate for Rs 99.00 with Gymora has been resumed. -Kotak Bank", "resumed"],
    ["PhonePe: AutoPay set up for Streamly Media, Rs 199 per month. Mandate id 44556.", "created"],
    ["Paytm: your UPI AutoPay for Tunebox of Rs 299 is successfully paused.", "paused"],
    ["Google Pay: You created a UPI AutoPay mandate for Rs 199 to Streamly Media.", "created"],
    ["Google Pay: You revoked the UPI mandate for Rs 199 to Streamly Media.", "revoked"],
  ])("%s", (text, event) => {
    for (const sender of SENDERS) {
      const p = parseCapture(text, AT, { sender });
      expect(p.kind, String(sender)).toBe("mandate");
      if (p.kind === "mandate") expect(p.event).toBe(event);
    }
  });

  it("reads the merchant of the production shapes", () => {
    const p = parseCapture("UPI-Mandate successfully created towards Streamly Media for Rs.199.00 -SBI", AT);
    expect(p).toMatchObject({ kind: "mandate", merchant: "Streamly Media" });
  });
});

describe("a mandate debit is still money (v8)", () => {
  it.each([
    "Rs.199 debited via UPI Mandate towards Streamly Media",
    "Rs.199.00 debited from A/c XX4417 on 05-12-26 via UPI Mandate towards Streamly Media. Ref 123456789012. -SBI",
    "UPI-Mandate of Rs.199.00 executed successfully towards Streamly Media from A/c XX4417 -SBI",
    "Rs 299 paid to Tunebox via UPI AutoPay mandate from A/c XX4417",
    "Money added: Rs 1,835 to Paytm Wallet. AutoPay set up for top-up.",
  ])("%s", (text) => {
    for (const sender of SENDERS) expect(kind(parseCapture(text, AT, { sender })), String(sender)).not.toBe("mandate");
  });

  it("books the actual debit as an expense", () => {
    expect(parseCapture("Rs.199 debited via UPI Mandate towards Streamly Media", AT, { sender: "VM-SBIUPI-S" })).toMatchObject({ kind: "money", type: "expense", amountMinor: 19900 });
  });
});

describe("a set-up sentence that also moves money goes to Review or money, never dropped (v8 review)", () => {
  it.each([
    "UPI-Mandate Rs.199.00 debits from A/c XX4417 towards Streamly Media. UPI-Mandate successfully created.",
    "UPI-Mandate successfully created. Rs.199.00 is debiting from A/c XX4417 towards Streamly Media.",
    "UPI-Mandate successfully created towards Streamly Media. Rs.199.00 will be charged from A/c XX4417.",
    "UPI-Mandate successfully created towards Streamly Media. Rs.199.00 kaat liya gaya A/c XX4417 se.",
    "UPI-Mandate successfully created towards Streamly Media. Rs.199.00 withdrawn from your account.",
    "UPI-Mandate for Rs.199.00 successfully created. Rs.199.00 A/c XX4417 Streamly Media.",
    "AutoPay set up for auto debit of Rs 199 to Streamly Media.",
    // Decimal after the last sentence end: the mandate word sits in an earlier sentence, so the amount is not its size.
    "UPI Mandate created. Balance 1.5 Rs 199 for Streamly Media",
  ])("%s", (text) => {
    for (const sender of SENDERS) expect(kind(parseCapture(text, AT, { sender })), String(sender)).not.toBe("mandate");
  });

  it("books the present-tense debit shape as money or Review", () => {
    const p = parseCapture("UPI-Mandate Rs.199.00 debits from A/c XX4417 towards Streamly Media. UPI-Mandate successfully created.", AT, { sender: "VM-SBIUPI-S" });
    expect(["money", "unknown"]).toContain(p.kind);
  });
});
