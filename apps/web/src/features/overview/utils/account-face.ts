import type { Account } from "@trace/shared/accounts";
import { cardFaces } from "@trace/ui-tokens";

/** The two stops of an account's card face: its own colour (a token) shaded darker, else its type's metal (the tokens' `cardFaces`). */
export function accountFace(account: Pick<Account, "type" | "color">): [string, string] {
  return account.color ? [`var(--t-row-${account.color})`, `color-mix(in oklch, var(--t-row-${account.color}), black 50%)`] : [...cardFaces.type[account.type]];
}
