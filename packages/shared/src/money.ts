/** Money is stored as integer paise (1 rupee = 100 paise). */
export type Paise = number;

export function rupeesToPaise(rupees: number): Paise {
  return Math.round(rupees * 100);
}

export function paiseToRupees(paise: Paise): number {
  return paise / 100;
}

const formatters = new Map<string, Intl.NumberFormat>();
let defaultCurrency = "INR";

/** The currency formatMoney uses when none is passed: the person's base currency, set when settings load. */
export function setDefaultCurrency(currency: string): void {
  defaultCurrency = currency;
}

function formatter(currency: string, whole: boolean): Intl.NumberFormat {
  const key = `${currency}:${whole}`;
  let f = formatters.get(key);
  if (!f) {
    // en-IN gives Indian digit grouping (₹1,23,450) for every currency.
    f = new Intl.NumberFormat("en-IN", {
      style: "currency",
      currency,
      minimumFractionDigits: whole ? 0 : 2,
      maximumFractionDigits: whole ? 0 : 2,
    });
    formatters.set(key, f);
  }
  return f;
}

/** The minus sign every amount shows: U+2212, not the ASCII hyphen (same width as "+", read as "minus"). */
export const MINUS = "\u2212";

/**
 * Paise as money for display: "₹1,23,450.50", "−₹250.00" (U+2212 minus). The one formatter every screen uses
 * (design.md §14). `whole` rounds to rupees ("₹1,23,451"), half away from zero on both sides (₹0.50 is ₹1,
 * −₹0.50 is −₹1), for hero figures. Never "−₹0": an amount that shows as zero shows without a sign.
 * packages/shared/src/money-golden.json pins the output; the Android app checks the same file.
 */
export function formatMoney(paise: Paise, options: { currency?: string; whole?: boolean } = {}): string {
  const { currency = defaultCurrency, whole = false } = options;
  const abs = Math.abs(paise);
  // Integer maths on paise, so rounding never meets a float like 22600.499999.
  const shown = whole ? Math.floor((abs + 50) / 100) : abs / 100;
  const text = formatter(currency, whole).format(shown);
  const zero = whole ? shown === 0 : Math.round(abs) === 0;
  return paise < 0 && !zero ? `${MINUS}${text}` : text;
}

/** Paise as whole rupees for totals, tiles and heroes ("₹1,23,451"); a single payment in a row shows paise instead. */
export function formatWhole(paise: Paise, options: { currency?: string } = {}): string {
  return formatMoney(paise, { ...options, whole: true });
}

/**
 * What someone typed ("1,23,450.5", "₹ 250", "-40", "−40") as paise, or null when it
 * isn't an amount. At most two decimals.
 */
export function parseAmount(text: string): Paise | null {
  // A pasted display amount may carry the U+2212 minus formatMoney shows.
  const cleaned = text.replace(/[₹,\s]/g, "").replace(/\u2212/g, "-");
  if (!/^-?\d+(\.\d{0,2})?$/.test(cleaned)) return null;
  const paise = rupeesToPaise(Number(cleaned));
  return Number.isSafeInteger(paise) ? paise : null;
}

/** Paise as a plain editable amount ("1234.5" style, no symbol or grouping): for form fields. */
export function amountInputValue(paise: Paise): string {
  if (paise === 0) return "";
  const rupees = paiseToRupees(paise);
  return Number.isInteger(rupees) ? String(rupees) : rupees.toFixed(2);
}
