/** Money is stored as integer paise (1 rupee = 100 paise). */
export type Paise = number;

export function rupeesToPaise(rupees: number): Paise {
  return Math.round(rupees * 100);
}

export function paiseToRupees(paise: Paise): number {
  return paise / 100;
}

// Indian units (K, L, Cr) are for INR only; every other currency reads K, M, B.
const compactIndian = new Intl.NumberFormat("en-IN", { notation: "compact", maximumFractionDigits: 1 });
const compactWestern = new Intl.NumberFormat("en-US", { notation: "compact", maximumFractionDigits: 1 });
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

/** The symbol of a currency as this app writes it ("₹" for INR, "$" for USD), from the same formatter as every amount; the base currency by default. */
export function currencySymbol(currency: string = defaultCurrency): string {
  return formatter(currency, true).formatToParts(0).find((p) => p.type === "currency")?.value ?? currency;
}

/**
 * Short money for axes and tooltips: "1.5L", "75K", "1.2Cr" for INR (Indian units come from the en-IN locale, not from
 * this code); "1.5M", "75K", "1.2B" for any other currency; under 1,000 the whole figure. `sign` puts the currency symbol first ("₹1.5L"). Negative amounts use the app's minus.
 */
export function formatCompact(paise: Paise, options: { currency?: string; sign?: boolean } = {}): string {
  const { currency = defaultCurrency, sign = false } = options;
  const text = (currency === "INR" ? compactIndian : compactWestern).format(Math.abs(paise) / 100);
  return `${paise < 0 ? MINUS : ""}${sign ? currencySymbol(currency) : ""}${text}`;
}

/** The minus sign every amount shows: U+2212, not the ASCII hyphen (same width as "+", read as "minus"). */
export const MINUS = "\u2212";

/**
 * Paise as money for display: "₹1,23,450.50", "−₹250.00" (U+2212 minus). The one formatter every screen uses
 * (design.md §14). `whole` rounds to rupees ("₹1,23,451"), half away from zero on both sides (₹0.50 is ₹1,
 * −₹0.50 is −₹1), for hero figures, EXCEPT a non-zero amount under ₹0.50, which keeps its paise ("₹0.40",
 * "−₹0.20") so nothing non-zero reads ₹0 (Android's `wholeOrSmall`). Never "−₹0": only a raw 0 shows as zero.
 * packages/shared/src/money-golden.json pins the output; the Android app checks the same file.
 */
export function formatMoney(paise: Paise, options: { currency?: string; whole?: boolean } = {}): string {
  const { currency = defaultCurrency, whole = false } = options;
  const abs = Math.abs(paise);
  // A non-zero amount under 50 paise would round to ₹0: keep its paise instead.
  if (whole && abs > 0 && abs < 50) return formatMoney(paise, { currency });
  // Integer maths on paise, so rounding never meets a float like 22600.499999.
  const shown = whole ? Math.floor((abs + 50) / 100) : abs / 100;
  const text = formatter(currency, whole).format(shown);
  const zero = whole ? shown === 0 : Math.round(abs) === 0;
  return paise < 0 && !zero ? `${MINUS}${text}` : text;
}

/**
 * The one whole-rupees rule, as paise (Android `wholeOrSmall`): rounded to whole rupees, half away from zero, except
 * a non-zero value that would round to 0, which keeps its paise (40 stays 40, -20 stays -20). Sums of shown figures
 * are taken over these values so a screen adds up.
 */
export function wholeOrSmall(paise: Paise): Paise {
  const abs = Math.abs(paise);
  const whole = Math.floor((abs + 50) / 100) * 100;
  if (whole === 0) return paise === 0 ? 0 : paise;
  return paise < 0 ? -whole : whole;
}

/**
 * What is left of `limit` after `spent`, built from the figures a screen shows (Android `shownLeft`): the shown
 * limit minus the shown spent; negative is over. If those are equal but the raw ones are not, the raw difference.
 * The result is already a shown figure: draw it with `formatShown`, not `formatWhole`.
 */
export function shownLeft(limit: Paise, spent: Paise): Paise {
  const left = wholeOrSmall(limit) - wholeOrSmall(spent);
  return left === 0 ? limit - spent : left;
}

/** A figure already through `wholeOrSmall` (or a sum or difference of such) as text: exact, paise only when it has them. */
export function formatShown(shown: Paise, options: { currency?: string } = {}): string {
  return formatMoney(shown, { ...options, whole: shown % 100 === 0 });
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
