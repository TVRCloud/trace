/** Where the accounts list is: the receipt shows an account only once it knows, and says "deleted" only then. */
export type AccountsLoad = "loading" | "error" | "ready";

export function accountsLoad(query: { data: unknown; isError: boolean }): AccountsLoad {
  return query.data ? "ready" : query.isError ? "error" : "loading";
}

/** What a row says for an account the list does not hold: deleted only when the list loaded without it. */
export function missingAccountText(load: AccountsLoad): string {
  if (load === "loading") return "Loading account";
  if (load === "error") return "Account";
  return "An account that was deleted";
}
