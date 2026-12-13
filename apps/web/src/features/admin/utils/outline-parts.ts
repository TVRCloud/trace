export type OutlinePart = { text: string; token: boolean };

/**
 * Splits a masked outline ("Rs {amt} debited from A/c XX9999 on 99-99-99 to {w}") into plain text and the
 * masked parts ({w}, {amt}, runs of 9) so the page can soften the masks and let the real words stand out.
 */
export function outlineParts(format: string): OutlinePart[] {
  return format
    .split(/(\{w\}|\{amt\}|9+)/)
    .filter((text) => text !== "")
    .map((text) => ({ text, token: /^(\{w\}|\{amt\}|9+)$/.test(text) }));
}
