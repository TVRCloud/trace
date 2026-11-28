import { useQuery } from "@tanstack/react-query";
import {
  type AccountFormValues,
  type FormErrors,
  accountFormFrom,
  emptyAccountForm,
  fieldForIssue,
  toCreateInput,
  toUpdateInput,
} from "@trace/shared/account-form";
import { ACCOUNT_TYPES, type AccountType } from "@trace/shared/accounts";
import { router, useNavigation, usePreventRemove } from "expo-router";
import { useEffect, useState } from "react";
import { Alert } from "react-native";
import { Haptics } from "@/lib/haptics";
import { AccountsApiError } from "../api/accounts-api";
import { accountsQuery } from "@/lib/accounts";
import { useAccountActions } from "./use-account-actions";
import { useSaveAccount } from "./use-save-account";

/**
 * The add/edit sheet's state (old account sheet): values, field errors,
 * saving with a short done tick, the discard guard, archive and restore.
 */
export function useAccountSheet(params: { id?: string; type?: string }) {
  const accounts = useQuery(accountsQuery);
  const account = params.id ? accounts.data?.find((a) => a.id === params.id) : undefined;
  const startType: AccountType = ACCOUNT_TYPES.includes(params.type as AccountType) ? (params.type as AccountType) : "bank";
  const [initial, setInitial] = useState<AccountFormValues>(() => (account ? accountFormFrom(account) : emptyAccountForm(startType)));
  const [values, setValues] = useState(initial);
  const [errors, setErrors] = useState<FormErrors>({});
  const [formError, setFormError] = useState<string>();
  const [done, setDone] = useState(false);
  const save = useSaveAccount();
  const actions = useAccountActions(setFormError);
  const navigation = useNavigation();

  // The list may arrive after the sheet opens (cold start on this screen).
  useEffect(() => {
    if (account && initial.name === "" && values.name === "") {
      const next = accountFormFrom(account);
      setInitial(next);
      setValues(next);
    }
  }, [account, initial.name, values.name]);

  const dirty = JSON.stringify(values) !== JSON.stringify(initial);

  usePreventRemove(dirty && !done, ({ data }) => {
    Alert.alert("Discard changes?", "Your edits to this account will be lost.", [
      { text: "Keep editing", style: "cancel" },
      { text: "Discard", style: "destructive", onPress: () => navigation.dispatch(data.action) },
    ]);
  });

  const set = <K extends keyof AccountFormValues>(key: K, value: AccountFormValues[K]) => {
    setValues((v) => ({ ...v, [key]: value }));
    setErrors((e) => ({ ...e, [key]: undefined }));
  };

  function finish() {
    Haptics.success();
    setDone(true);
    setTimeout(() => router.back(), 500);
  }

  async function submit() {
    setFormError(undefined);
    try {
      if (account) {
        const parsed = toUpdateInput(values, account);
        if (!parsed.ok) return fail(parsed.errors);
        if (parsed.input) await save.mutateAsync({ kind: "update", account, input: parsed.input });
      } else {
        const parsed = toCreateInput(values, save.createId);
        if (!parsed.ok) return fail(parsed.errors);
        await save.mutateAsync({ kind: "create", input: parsed.input });
      }
      finish();
    } catch (error) {
      if (error instanceof AccountsApiError && error.issues.length) {
        const next: FormErrors = {};
        for (const issue of error.issues) {
          const field = fieldForIssue(issue.path);
          if (field) next[field] = issue.message;
        }
        if (Object.keys(next).length) return fail(next);
      }
      Haptics.warn();
      setFormError(error instanceof Error && error.message !== "Network request failed" ? error.message : "Can't reach Trace. Check your connection and try again.");
    }
  }

  function fail(next: FormErrors) {
    Haptics.warn();
    setErrors(next);
  }

  function archive() {
    if (!account) return;
    Alert.alert(
      `Archive ${account.name}?`,
      "It leaves Home and the account lists. Its history stays, and you can bring it back from the Archived section.",
      [
        { text: "Cancel", style: "cancel" },
        {
          text: "Archive",
          style: "destructive",
          onPress: () => {
            actions.archive(account);
            setDone(true);
            setTimeout(() => router.back(), 50);
          },
        },
      ],
    );
  }

  function restore() {
    if (!account) return;
    actions.restore(account);
    finish();
  }

  function remove() {
    if (!account) return;
    Alert.alert(`Delete ${account.name}?`, "No transaction uses it, so nothing else changes. This can't be undone.", [
      { text: "Cancel", style: "cancel" },
      {
        text: "Delete",
        style: "destructive",
        onPress: () => {
          actions.remove(account);
          setDone(true);
          setTimeout(() => router.back(), 50);
        },
      },
    ]);
  }

  return { account, loading: !!params.id && accounts.isPending, values, errors, formError, set, dirty, done, saving: save.isPending, submit, archive, restore, remove };
}
