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

/**
 * Paise as money for display: "₹1,23,450.50", "-₹250.00". The one formatter
 * every screen uses (design.md §14). `whole` rounds to rupees ("₹1,23,451"),
 * for hero figures.
 */
export function formatMoney(paise: Paise, options: { currency?: string; whole?: boolean } = {}): string {
  const { currency = defaultCurrency, whole = false } = options;
  // Avoid "-₹0" when a tiny negative rounds to zero.
  const rupees = paiseToRupees(paise);
  const shown = whole ? Math.round(rupees) : rupees;
  return formatter(currency, whole).format(shown === 0 ? 0 : shown);
}

/**
 * What someone typed ("1,23,450.5", "₹ 250", "-40") as paise, or null when it
 * isn't an amount. At most two decimals.
 */
export function parseAmount(text: string): Paise | null {
  const cleaned = text.replace(/[₹,\s]/g, "");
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
