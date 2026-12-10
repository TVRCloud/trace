// The bank or provider behind an account (bank account, card, wallet). Stored as
// the id on `accounts.institution` (null when not known). The same list lives in
// the Android app (apps/mobile/lib/core/institutions.dart); keep the two in step.
// Used to tell accounts apart in pickers ("HDFC · •• 4321") and to offer a shared
// credit limit only between cards of one bank.

export type Institution = {
  id: string;
  /** Full name, shown in the bank picker. */
  name: string;
  /** Short name, shown in account rows. */
  short: string;
  /** Lower-case words that, found in an account or card name, suggest this institution. */
  hints: readonly string[];
};

export const INSTITUTIONS = [
  { id: "hdfc", name: "HDFC Bank", short: "HDFC", hints: ["hdfc"] },
  { id: "icici", name: "ICICI Bank", short: "ICICI", hints: ["icici"] },
  { id: "sbi", name: "State Bank of India", short: "SBI", hints: ["sbi", "state bank"] },
  { id: "axis", name: "Axis Bank", short: "Axis", hints: ["axis"] },
  { id: "kotak", name: "Kotak Mahindra Bank", short: "Kotak", hints: ["kotak"] },
  { id: "idfc", name: "IDFC FIRST Bank", short: "IDFC FIRST", hints: ["idfc"] },
  { id: "indusind", name: "IndusInd Bank", short: "IndusInd", hints: ["indusind"] },
  { id: "yes", name: "Yes Bank", short: "Yes Bank", hints: ["yes bank"] },
  { id: "pnb", name: "Punjab National Bank", short: "PNB", hints: ["pnb", "punjab national"] },
  { id: "bob", name: "Bank of Baroda", short: "BoB", hints: ["bank of baroda", "baroda"] },
  { id: "canara", name: "Canara Bank", short: "Canara", hints: ["canara"] },
  { id: "union", name: "Union Bank of India", short: "Union", hints: ["union bank"] },
  { id: "federal", name: "Federal Bank", short: "Federal", hints: ["federal"] },
  { id: "rbl", name: "RBL Bank", short: "RBL", hints: ["rbl"] },
  { id: "au", name: "AU Small Finance Bank", short: "AU", hints: ["au bank", "au small"] },
  { id: "idbi", name: "IDBI Bank", short: "IDBI", hints: ["idbi"] },
  { id: "boi", name: "Bank of India", short: "BOI", hints: ["bank of india"] },
  { id: "indian", name: "Indian Bank", short: "Indian Bank", hints: ["indian bank"] },
  { id: "iob", name: "Indian Overseas Bank", short: "IOB", hints: ["indian overseas", "iob"] },
  { id: "south_indian", name: "South Indian Bank", short: "SIB", hints: ["south indian"] },
  { id: "hsbc", name: "HSBC", short: "HSBC", hints: ["hsbc"] },
  { id: "sc", name: "Standard Chartered", short: "StanChart", hints: ["standard chartered", "stanchart"] },
  { id: "amex", name: "American Express", short: "Amex", hints: ["amex", "american express"] },
  { id: "onecard", name: "OneCard", short: "OneCard", hints: ["onecard"] },
  { id: "paytm", name: "Paytm Payments Bank", short: "Paytm", hints: ["paytm"] },
  { id: "airtel", name: "Airtel Payments Bank", short: "Airtel", hints: ["airtel"] },
  { id: "amazon_pay", name: "Amazon Pay", short: "Amazon Pay", hints: ["amazon pay", "amazonpay"] },
  { id: "phonepe", name: "PhonePe", short: "PhonePe", hints: ["phonepe"] },
  { id: "jupiter", name: "Jupiter", short: "Jupiter", hints: ["jupiter"] },
  { id: "fi", name: "Fi", short: "Fi", hints: ["fi money"] },
] as const satisfies readonly Institution[];

export type InstitutionId = (typeof INSTITUTIONS)[number]["id"];

export const INSTITUTION_IDS = INSTITUTIONS.map((i) => i.id) as [InstitutionId, ...InstitutionId[]];

const BY_ID = new Map<string, Institution>(INSTITUTIONS.map((i) => [i.id, i]));

export function institutionById(id: string | null | undefined): Institution | null {
  return id ? (BY_ID.get(id) ?? null) : null;
}

/** A best guess from an account or card name ("HDFC Regalia" is HDFC), or null. Longest hint wins. */
export function guessInstitution(name: string): InstitutionId | null {
  const text = ` ${name.toLowerCase().replace(/[^a-z0-9]+/g, " ")} `;
  let best: { id: InstitutionId; len: number } | null = null;
  for (const i of INSTITUTIONS) {
    for (const h of i.hints) {
      if (text.includes(` ${h} `) && (!best || h.length > best.len)) best = { id: i.id, len: h.length };
    }
  }
  return best?.id ?? null;
}

/**
 * Whether two accounts may share a credit limit by their institutions (ADR 0028 amendment): yes when both are the
 * same, and also when either is not known (old data); the apps steer people to same-bank cards anyway.
 */
export function sameInstitution(a: string | null | undefined, b: string | null | undefined): boolean {
  return !a || !b || a === b;
}
