// Small checks for URL search params, in place of zod: the route files load with the first page, and zod would
// come along with them. A bad or missing value becomes undefined, never an error page.

/** The value when it is a non-empty string; numbers (the router parses "5" to 5) are kept as text. */
export function optionalText(value: unknown): string | undefined {
  if (typeof value === "string") return value === "" ? undefined : value;
  if (typeof value === "number" && Number.isFinite(value)) return String(value);
  return undefined;
}

/** The value when it is a YYYY-MM-DD date string. */
export function optionalDate(value: unknown): string | undefined {
  return typeof value === "string" && /^\d{4}-\d{2}-\d{2}$/.test(value) ? value : undefined;
}
