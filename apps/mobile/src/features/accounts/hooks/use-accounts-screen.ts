import { useQuery } from "@tanstack/react-query";
import type { Account, AccountType } from "@trace/shared/accounts";
import { router } from "expo-router";
import { useCallback, useState } from "react";
import type { SnackbarMessage } from "@/components/ui/snackbar";
import { Haptics } from "@/lib/haptics";
import { accountsQuery } from "../api/accounts-api";
import { useAccountActions } from "./use-account-actions";

/**
 * The Accounts tab's state and actions: the list, the snackbar (archive with
 * Undo, errors), opening the add/edit sheet, and moving accounts up or down.
 */
export function useAccountsScreen() {
  const query = useQuery(accountsQuery);
  const all = query.data ?? [];
  const [snack, setSnack] = useState<SnackbarMessage | null>(null);
  const show = useCallback((text: string, action?: SnackbarMessage["action"]) => setSnack({ id: Date.now(), text, action }), []);
  const actions = useAccountActions((message) => show(message));

  const archive = (account: Account) => {
    Haptics.warn();
    actions.archive(account);
    show(`Archived ${account.name}`, { label: "Undo", onPress: () => actions.restore(account) });
  };

  const move = (account: Account, by: -1 | 1) => {
    const live = all.filter((a) => a.archivedAt === null).map((a) => a.id);
    const from = live.indexOf(account.id);
    const to = from + by;
    if (from < 0 || to < 0 || to >= live.length) return;
    Haptics.select();
    live.splice(to, 0, ...live.splice(from, 1));
    actions.reorder([...live, ...all.filter((a) => a.archivedAt !== null).map((a) => a.id)]);
  };

  return {
    query,
    all,
    snack,
    hideSnack: useCallback(() => setSnack(null), []),
    archive,
    move,
    add: (type: AccountType = "bank") => router.push({ pathname: "/account", params: { type } }),
    open: (account: Account) => router.push({ pathname: "/account", params: { id: account.id } }),
  };
}
