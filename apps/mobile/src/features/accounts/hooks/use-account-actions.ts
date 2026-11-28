import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Account, UpdateAccountInput } from "@trace/shared/accounts";
import { accountsQuery } from "@/lib/accounts";
import { deleteAccount, reorderAccounts, updateAccount } from "../api/accounts-api";

/** Replaces one account in the cached list (or removes it when `next` is null). */
function patchList(list: Account[] | undefined, id: string, next: Account | null): Account[] | undefined {
  if (!list) return list;
  return next ? list.map((a) => (a.id === id ? next : a)) : list.filter((a) => a.id !== id);
}

/**
 * Archive, restore, delete and reorder: each changes the list at once
 * (optimistic) and rolls back if the server says no; `onError` gets the
 * server's message for the screen to show.
 */
export function useAccountActions(onError: (message: string) => void) {
  const queryClient = useQueryClient();
  const key = accountsQuery.queryKey;
  const refresh = () => void queryClient.invalidateQueries({ queryKey: ["accounts"] });

  const change = useMutation({
    mutationFn: ({ account, input }: { account: Account; input: UpdateAccountInput }) => updateAccount(account.id, input),
    onMutate: async ({ account, input }) => {
      await queryClient.cancelQueries({ queryKey: key });
      const previous = queryClient.getQueryData(key);
      if (input.archived !== undefined) {
        queryClient.setQueryData(key, (list) => patchList(list, account.id, { ...account, archivedAt: input.archived ? Date.now() : null }));
      }
      return { previous };
    },
    onError: (error, _vars, context) => {
      queryClient.setQueryData(key, context?.previous);
      onError(error.message);
    },
    onSettled: refresh,
  });

  const remove = useMutation({
    mutationFn: (account: Account) => deleteAccount(account.id),
    onMutate: async (account) => {
      await queryClient.cancelQueries({ queryKey: key });
      const previous = queryClient.getQueryData(key);
      queryClient.setQueryData(key, (list) => patchList(list, account.id, null));
      return { previous };
    },
    onError: (error, _account, context) => {
      queryClient.setQueryData(key, context?.previous);
      onError(error.message);
    },
    onSettled: refresh,
  });

  const reorder = useMutation({
    mutationFn: (ids: string[]) => reorderAccounts(ids),
    onMutate: async (ids) => {
      await queryClient.cancelQueries({ queryKey: key });
      const previous = queryClient.getQueryData(key);
      queryClient.setQueryData(key, (list) =>
        list ? [...list].sort((a, b) => ids.indexOf(a.id) - ids.indexOf(b.id)).map((a, i) => ({ ...a, sortOrder: i })) : list,
      );
      return { previous };
    },
    onError: (error, _ids, context) => {
      queryClient.setQueryData(key, context?.previous);
      onError(error.message);
    },
    onSettled: refresh,
  });

  return {
    archive: (account: Account) => change.mutate({ account, input: { archived: true } }),
    restore: (account: Account) => change.mutate({ account, input: { archived: false } }),
    remove: (account: Account) => remove.mutate(account),
    reorder: (ids: string[]) => reorder.mutate(ids),
  };
}
