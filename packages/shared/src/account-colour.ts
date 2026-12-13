import { ACCOUNT_SWATCHES, ACCOUNT_TYPE_COLORS, type Account, type AccountColor } from "./accounts";

// The colour a new account gets without the person picking one. Mirrored in the Android app
// (apps/mobile/lib/core/account_colour.dart); both read account-colour-golden.json. The institutions list has no
// brand colours, so only the palette rule applies: the first swatch the fewest active accounts wear (a swatch nobody
// wears first; once every swatch is worn, the least worn, which cycles through them in order).

/** What the rule needs of an account: its type, own colour and whether it is archived. */
export type ColourUse = Pick<Account, "type" | "color" | "archivedAt">;

/** The swatch to give a new account, given the person's accounts. Archived accounts do not count. */
export function autoAccountColor(accounts: readonly ColourUse[]): AccountColor {
  const worn = new Map<AccountColor, number>();
  for (const a of accounts) {
    if (a.archivedAt !== null) continue;
    const colour = a.color ?? ACCOUNT_TYPE_COLORS[a.type];
    worn.set(colour, (worn.get(colour) ?? 0) + 1);
  }
  let best: AccountColor = ACCOUNT_SWATCHES[0];
  let fewest = Number.POSITIVE_INFINITY;
  for (const swatch of ACCOUNT_SWATCHES) {
    const n = worn.get(swatch) ?? 0;
    if (n < fewest) {
      best = swatch;
      fewest = n;
    }
  }
  return best;
}
