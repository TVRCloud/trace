import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useRef } from "react";
import type { Account, CreateAccountInput, UpdateAccountInput } from "@trace/shared/accounts";
import type { Settings } from "@trace/shared/settings";
import { newId } from "@trace/shared/id";
import { accountsQuery } from "@/lib/accounts";
import { createAccount, updateAccount } from "../api/accounts-api";

type Save =
  | { kind: "create"; input: CreateAccountInput }
  /** `base` is the updatedAt the edit started from; a 409 CONFLICT means it changed on another device. */
  | { kind: "update"; account: Account; input: UpdateAccountInput; base?: number };

/**
 * Creates or changes an account. A create keeps one id for the form's life,
 * so a retry after a lost response returns the same account (ADR 0024).
 * The form shows failures itself (meta.inline), so no toast doubles them.
 */
export function useSaveAccount() {
  const queryClient = useQueryClient();
  const createId = useRef(newId());
  const mutation = useMutation({
    mutationFn: (save: Save) => (save.kind === "create" ? createAccount(save.input) : updateAccount(save.account.id, save.input, save.base)),
    meta: { inline: true, action: "save the account" },
    onSuccess: (account, save) => {
      createId.current = newId();
      queryClient.setQueryData(accountsQuery.queryKey, (list) => {
        if (!list) return [account];
        return list.some((a) => a.id === account.id) ? list.map((a) => (a.id === account.id ? account : a)) : [...list, account];
      });
      // Money in the app fixes the base currency: set it here instead of refetching settings.
      if (save.kind === "create" && account.openingBalance !== 0) {
        queryClient.setQueryData<Settings>(["settings"], (s) => (s && !s.currencyLocked ? { ...s, currencyLocked: true } : s));
      }
      void queryClient.invalidateQueries({ queryKey: ["accounts"] });
      void queryClient.invalidateQueries({ queryKey: ["overview"] });
      // "Counts as savings" and balances move the money plan (ADR 0036).
      void queryClient.invalidateQueries({ queryKey: ["plan"] });
    },
  });
  /** The id for the next create; it stays the same across retries until one succeeds. */
  return Object.assign(mutation, { createId: createId.current });
}
