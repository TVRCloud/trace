import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useRef } from "react";
import type { Account, CreateAccountInput, UpdateAccountInput } from "@trace/shared/accounts";
import { newId } from "@trace/shared/id";
import { accountsQuery } from "@/lib/accounts";
import { createAccount, updateAccount } from "../api/accounts-api";

type Save = { kind: "create"; input: CreateAccountInput } | { kind: "update"; account: Account; input: UpdateAccountInput };

/**
 * Creates or changes an account. A create keeps one id for the form's life,
 * so a retry after a lost response returns the same account (ADR 0024).
 */
export function useSaveAccount() {
  const queryClient = useQueryClient();
  const createId = useRef(newId());
  const mutation = useMutation({
    mutationFn: (save: Save) => (save.kind === "create" ? createAccount(save.input) : updateAccount(save.account.id, save.input)),
    onSuccess: (account) => {
      createId.current = newId();
      queryClient.setQueryData(accountsQuery.queryKey, (list) => {
        if (!list) return [account];
        return list.some((a) => a.id === account.id) ? list.map((a) => (a.id === account.id ? account : a)) : [...list, account];
      });
      void queryClient.invalidateQueries({ queryKey: ["accounts"] });
    },
  });
  /** The id for the next create; it stays the same across retries until one succeeds. */
  return Object.assign(mutation, { createId: createId.current });
}
