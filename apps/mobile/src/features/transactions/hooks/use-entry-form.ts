import { type InfiniteData, useQuery, useQueryClient } from "@tanstack/react-query";
import { newId } from "@trace/shared/id";
import {
  type TransactionFormErrors,
  type TransactionFormValues,
  emptyTransactionForm,
  toCreateTransaction,
  toUpdateTransaction,
  transactionErrors,
  transactionFormFrom,
} from "@trace/shared/transaction-form";
import { type Transaction, type TransactionPage, applyKeypad } from "@trace/shared/transactions";
import { router, useNavigation, usePreventRemove } from "expo-router";
import Storage from "expo-sqlite/kv-store";
import { useEffect, useRef, useState } from "react";
import { Alert } from "react-native";
import { useTransactionActions } from "@/hooks/use-transaction-actions";
import { accountsQuery } from "@/lib/accounts";
import { Haptics } from "@/lib/haptics";
import { TransactionError, getTransaction } from "@/lib/transactions";

const LAST_ACCOUNT = "trace.lastAccount";

/**
 * The New entry sheet's state (old add-transaction sheet): values, keypad
 * input with a shake on refused keys, saving with a short done tick, the
 * discard guard, and the last account used as the default.
 */
export function useEntryForm(editId?: string) {
  const accounts = useQuery(accountsQuery);
  const queryClient = useQueryClient();
  // Editing: shown at once from any loaded list page, then confirmed by the server.
  const fromList = (): Transaction | undefined =>
    queryClient
      .getQueriesData<InfiniteData<TransactionPage>>({ queryKey: ["transactions"] })
      .flatMap(([, data]) => data?.pages.flatMap((p) => p.items) ?? [])
      .find((t) => t.id === editId);
  const one = useQuery({ queryKey: ["transaction", editId], queryFn: () => getTransaction(editId!), enabled: !!editId, initialData: editId ? fromList : undefined });
  const editing = editId ? one.data : undefined;
  const live = (accounts.data ?? []).filter((a) => a.archivedAt === null);
  const [values, setValues] = useState<TransactionFormValues>(() => (editing ? transactionFormFrom(editing) : emptyTransactionForm("")));
  const [initial, setInitial] = useState(values);
  // The row may arrive after the sheet opens (cold start on this sheet).
  useEffect(() => {
    if (editing && !values.amount && !initial.amount) {
      const next = transactionFormFrom(editing);
      setValues(next);
      setInitial(next);
    }
  }, [editing, values.amount, initial.amount]);
  const [errors, setErrors] = useState<TransactionFormErrors>({});
  const [shake, setShake] = useState(0);
  const [done, setDone] = useState(false);
  const id = useRef(newId());
  const { create, update, remove } = useTransactionActions();
  const navigation = useNavigation();

  // Default account: the last one used here, else the first.
  useEffect(() => {
    if (values.accountId || !live.length) return;
    const last = Storage.getItemSync(LAST_ACCOUNT);
    const pick = live.find((a) => a.id === last)?.id ?? live[0]!.id;
    setValues((v) => ({ ...v, accountId: pick, toAccountId: v.toAccountId || (live.find((a) => a.id !== pick)?.id ?? "") }));
  }, [live, values.accountId]);

  const dirty = values.amount !== initial.amount || values.payee !== initial.payee || values.categoryId !== initial.categoryId;
  usePreventRemove(dirty && !done, ({ data }) => {
    Alert.alert("Discard this entry?", "What you typed will be lost.", [
      { text: "Keep editing", style: "cancel" },
      { text: "Discard", style: "destructive", onPress: () => navigation.dispatch(data.action) },
    ]);
  });

  const set = <K extends keyof TransactionFormValues>(key: K, value: TransactionFormValues[K]) => {
    setValues((v) => ({ ...v, [key]: value, ...(key === "type" && value !== v.type ? { categoryId: "" } : {}) }));
    setErrors((e) => ({ ...e, [key]: undefined, form: undefined }));
  };

  const key = (k: string) => {
    const next = applyKeypad(values.amount, k);
    if (next === null) {
      Haptics.warn();
      setShake((n) => n + 1);
      return;
    }
    set("amount", next);
  };

  /** Picking the account already on the other end swaps the two (old TransferEnds). */
  const pickAccount = (end: "accountId" | "toAccountId", accountId: string) => {
    const other = end === "accountId" ? "toAccountId" : "accountId";
    setValues((v) => (v[other] === accountId ? { ...v, [end]: accountId, [other]: v[end] } : { ...v, [end]: accountId }));
    setErrors((e) => ({ ...e, [end]: undefined }));
  };

  async function save() {
    try {
      if (editing) {
        const parsed = toUpdateTransaction(values, editing);
        if (!parsed.ok) return fail(parsed.errors);
        if (parsed.input) await update.mutateAsync({ id: editing.id, input: parsed.input });
      } else {
        const parsed = toCreateTransaction(values, id.current);
        if (!parsed.ok) return fail(parsed.errors);
        await create.mutateAsync(parsed.input);
        Storage.setItemSync(LAST_ACCOUNT, values.accountId);
      }
      Haptics.success();
      setDone(true);
      setTimeout(() => router.back(), 520);
    } catch (e) {
      if (e instanceof TransactionError && e.issues.length) return fail(transactionErrors(e.issues));
      fail({ form: e instanceof Error && e.message !== "Network request failed" ? e.message : "Can't reach Trace. Check your connection and try again." });
    }
  }

  function fail(next: TransactionFormErrors) {
    Haptics.warn();
    setErrors(next);
    if (next.amount) setShake((n) => n + 1);
  }

  function destroy() {
    if (!editing) return;
    Alert.alert("Delete this transaction?", "It stops counting in your balances and totals. You can undo right after.", [
      { text: "Cancel", style: "cancel" },
      {
        text: "Delete",
        style: "destructive",
        onPress: () => {
          remove.mutate(editing);
          setDone(true);
          setTimeout(() => router.back(), 50);
        },
      },
    ]);
  }

  return {
    editing,
    /** Unsaved edits: closing asks first. */
    guarded: dirty && !done,
    loadingEdit: !!editId && !editing,
    accounts: live,
    accountsLoaded: accounts.isSuccess,
    values,
    errors,
    shake,
    done,
    saving: create.isPending || update.isPending,
    set,
    key,
    clearAmount: () => set("amount", ""),
    pickAccount,
    save,
    destroy,
  };
}
