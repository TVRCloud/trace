/** The fewest characters worth sending to the server. */
export const SEARCH_MIN = 2;
/** How long typing must pause before the search is sent. */
export const SEARCH_DELAY_MS = 250;

/** The longest search the server accepts (`q` is at most 100 characters). */
export const SEARCH_MAX = 100;

/** What was typed, as a search term: trimmed, runs of spaces collapsed ("  Asha   K " is "Asha K"), and no longer than the server takes. */
export function normalizeTerm(text: string): string {
  return text.trim().replace(/\s+/g, " ").slice(0, SEARCH_MAX).trim();
}

/** The term to search for, or "" while it is too short to be worth a request. */
export function searchTerm(text: string, min = SEARCH_MIN): string {
  const term = normalizeTerm(text);
  return term.length >= min ? term : "";
}
