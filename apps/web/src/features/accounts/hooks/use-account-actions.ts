import { useMutation, useQueryClient } from "@tanstack/react-query";
import type { Account, UpdateAccountInput } from "@trace/shared/accounts";
import { toast } from "sonner";
import { accountsQuery } from "@/lib/accounts";
import { describeError } from "@/lib/api-error";
import { deleteAccount, reorderAccounts, updateAccount } from "../api/accounts-api";

/** Replaces one account in the cached list (or removes it when `next` is null). */
function patchList(list: Account[] | undefined, id: string, next: Account | null): Account[] | undefined {
  if (!list) return list;
  return next ? list.map((a) => (a.id === id ? next : a)) : list.filter((a) => a.id !== id);
}

/**
 * Archive, restore, delete and reorder: each updates the list at once
 * (optimistic) and rolls back if the server says no. Archive offers Undo.
 */
export function useAccountActions() {
  const queryClient = useQueryClient();
  const key = accountsQuery.queryKey;

  // Home's account strip comes with the overview; the plan's balances and bills follow the accounts too.
  // Returned from onSettled: the mutation stays pending until the lists are fresh.
  const refresh = () => Promise.all(["accounts", "overview", "plan"].map((k) => queryClient.invalidateQueries({ queryKey: [k] })));

  const change = useMutation({
    mutationFn: ({ account, input }: { account: Account; input: UpdateAccountInput; undo?: boolean }) => updateAccount(account.id, input),
    onMutate: async ({ account, input }) => {
      await queryClient.cancelQueries({ queryKey: key });
      const previous = queryClient.getQueryData(key);
      if (input.archived !== undefined) {
        const archivedAt = input.archived ? Date.now() : null;
        queryClient.setQueryData(key, (list) => patchList(list, account.id, { ...account, archivedAt }));
      }
      return { previous };
    },
    onError: (error, { input }, context) => {
      queryClient.setQueryData(key, context?.previous);
      toast.error(describeError(error, input.archived === false ? "restore the account" : input.archived ? "archive the account" : "save the account"));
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
    onError: (error, account, context) => {
      queryClient.setQueryData(key, context?.previous);
      toast.error(describeError(error, `delete ${account.name}`));
    },
    onSuccess: (_data, account) => toast.success(`Deleted ${account.name}`),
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
      toast.error(describeError(error, "save the new order"));
    },
    onSettled: refresh,
  });

  function archive(account: Account) {
    change.mutate(
      { account, input: { archived: true } },
      {
        onSuccess: () =>
          toast(`Archived ${account.name}`, {
            action: { label: "Undo", onClick: () => change.mutate({ account, input: { archived: false } }) },
          }),
      },
    );
  }

  function restore(account: Account) {
    change.mutate({ account, input: { archived: false } }, { onSuccess: () => toast.success(`${account.name} is back`) });
  }

  return {
    archive,
    restore,
    remove: (account: Account) => remove.mutate(account),
    reorder: (ids: string[]) => reorder.mutate(ids),
  };
}
