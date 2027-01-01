import { type AccountFormValues, cardStartOwed } from "@trace/shared/account-form";
import { autoAccountColor } from "@trace/shared/account-colour";
import type { Account, AccountType } from "@trace/shared/accounts";
import type { InstitutionId } from "@trace/shared/institutions";
import { parseAmount } from "@trace/shared/money";
import { useQuery } from "@tanstack/react-query";
import { useRef, useState } from "react";
import { DraftNotice } from "@/components/feedback/draft-notice";
import { PendingHint } from "@/components/feedback/pending-hint";
import { SaveProblem } from "@/components/feedback/save-problem";
import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { useFocusFirstError } from "@/hooks/use-focus-first-error";
import { useFormDraft } from "@/hooks/use-form-draft";
import { useReportDirty } from "@/hooks/use-report-dirty";
import { accountsQuery } from "@/lib/accounts";
import { readDraft } from "@/lib/drafts";
import { cn } from "@/lib/utils";
import { useAccountSubmit } from "../hooks/use-account-submit";
import { type AccountFormState, emptyFormState, formStateFrom, pickInstitution, renameAccount, toFormState, toFormValues } from "../utils/bank-fields";
import { hiddenFieldsFilled } from "../utils/more-details";
import { AccountFormFields } from "./account-form-fields";
import { CardFace } from "./card-face";

/** An empty form for a new account, with the colour already chosen: the first swatch the person's active accounts use least. */
const newFormState = (type: AccountType, accounts: readonly Account[]): AccountFormState => ({ ...emptyFormState(type), color: autoAccountColor(accounts) });

/** A save from the pending list reopened to fix (issue #56): what was typed, and the queued entry it replaces. */
type Fix = { draft?: AccountFormValues; outboxKey?: string; createId?: string };
export type DialogState = ({ mode: "create"; type: AccountType } & Fix) | ({ mode: "edit"; account: Account } & Fix) | null;

/** The title of the add or edit view for this state. */
export function accountTitle(state: NonNullable<DialogState>): string {
  if (state.mode === "create") return "New account";
  return state.account.archivedAt ? "Archived account" : "Edit account";
}

/**
 * Add or edit an account (old account sheet): live card preview, then the fields. It sits in a side panel on wide
 * windows and a dialog on narrow ones; `onDirtyChange` tells the frame whether closing needs to ask first.
 */
export function AccountForm({
  state,
  onClose,
  onArchive,
  onDelete,
  onDirtyChange,
}: {
  state: NonNullable<DialogState>;
  onClose: () => void;
  onArchive: (account: Account) => void;
  onDelete: (account: Account) => void;
  onDirtyChange?: (dirty: boolean) => void;
}) {
  // The form is built from the person's accounts (a shared limit is read off them): start it once they are loaded.
  const loaded = !useQuery(accountsQuery).isPending;
  return (
    <AccountFormBody
      key={`${state.mode === "edit" ? state.account.id : `new-${state.type}`}-${state.outboxKey ?? ""}-${loaded}`}
      state={state}
      onClose={onClose}
      onArchive={onArchive}
      onDelete={onDelete}
      onDirtyChange={onDirtyChange}
    />
  );
}

function AccountFormBody({
  state,
  onClose,
  onArchive,
  onDelete,
  onDirtyChange,
}: {
  state: NonNullable<DialogState>;
  onClose: () => void;
  onArchive: (account: Account) => void;
  onDelete: (account: Account) => void;
  onDirtyChange?: (dirty: boolean) => void;
}) {
  const account = state.mode === "edit" ? state.account : null;
  const all = useQuery(accountsQuery).data ?? [];
  const formRef = useRef<HTMLFormElement>(null);
  // Taken once: the accounts can change under an open form (another is archived), which must not look like an edit.
  const [initial] = useState(() => (account ? formStateFrom(account, all) : newFormState(state.mode === "create" ? state.type : "bank", all)));
  // A fix from the pending list opens with what was queued; otherwise a draft kept from a reload, if any.
  const draftKey = `account.${account?.id ?? "new"}`;
  const [restored] = useState(() => {
    const saved = state.draft ?? readDraft<AccountFormValues>(draftKey);
    return saved ? toFormState(!account && saved.color === null ? { ...saved, color: autoAccountColor(all) } : saved, account) : null;
  });
  const [values, setValues] = useState<AccountFormState>(restored ?? initial);
  const [moreOpen] = useState(() => !!account || (restored !== null && hiddenFieldsFilled(restored, initial)));
  const dirty = JSON.stringify(values) !== JSON.stringify(initial);
  const draft = useFormDraft(draftKey, values, dirty);
  const [showDraft, setShowDraft] = useState(!state.draft && !!restored);
  const s = useAccountSubmit({ account, all, values, setValues, createId: state.createId, outboxKey: state.outboxKey, onClose });
  useFocusFirstError(formRef, s.attempt);

  const set = <K extends keyof AccountFormState>(key: K, value: AccountFormState[K]) => {
    setValues((v) => ({ ...v, [key]: value }));
    s.setErrors((e) => ({ ...e, [key]: undefined }));
  };
  // The name guesses the bank until one is picked; a new bank drops a partner card of another bank.
  const rename = (name: string) => {
    setValues((v) => renameAccount(v, name, all, account?.id ?? null));
    s.setErrors((e) => ({ ...e, name: undefined, institution: undefined, shareLimitWith: undefined }));
  };
  const pickBank = (institution: InstitutionId | null) => {
    setValues((v) => pickInstitution(v, institution, all, account?.id ?? null));
    s.setErrors((e) => ({ ...e, institution: undefined, shareLimitWith: undefined }));
  };

  // Tell the frame while there are unsaved edits; a saved form is not "unsaved" while it closes.
  useReportDirty(dirty && !s.save.isSuccess, onDirtyChange);

  const preview = {
    name: values.name,
    type: values.type,
    color: values.color,
    card: values.type === "credit_card" ? { network: values.network, nameOnCard: values.nameOnCard || null, lastFour: values.lastFour || null, creditLimit: null, billDay: null, dueDay: null, creditLineId: "", billTogether: false } : null,
    matchDigits: values.matchDigits.split(/[\s,]+/).filter((d) => d.length === 4),
    balance: (() => {
      if (values.type !== "credit_card") return parseAmount(values.balance) ?? 0;
      // What the card will owe, also when typed as available credit (0 until it can be worked out).
      const start = cardStartOwed(toFormValues(values));
      return "error" in start ? 0 : -start.owed;
    })(),
  };

  return (
    <form
      ref={formRef}
      onSubmit={(e) => {
        e.preventDefault();
        s.submit();
      }}
      noValidate
      className="flex flex-col gap-6"
    >
      {/* Small on a new account, so the name is in view without scrolling. */}
      <div className={cn("mx-auto py-2", account ? "w-[min(100%,20rem)]" : "w-[min(100%,13rem)]")} style={{ filter: "drop-shadow(0 1.5rem 2.5rem rgb(0 0 0 / 0.3))" }}>
        <CardFace account={preview} />
      </div>
      {showDraft ? (
        <DraftNotice
          onStartOver={() => {
            draft.discardDraft();
            setValues(initial);
            setShowDraft(false);
          }}
        />
      ) : null}
      <AccountFormFields values={values} errors={s.errors} set={set} rename={rename} pickBank={pickBank} editing={!!account} accounts={all} selfId={account?.id ?? null} hasTransactions={account?.hasTransactions ?? false} moreOpen={moreOpen} />

      {account && !account.archivedAt ? (
        <div className="flex flex-col gap-2 border-t border-line2 pt-4">
          <Button type="button" variant="destructive" onClick={() => onArchive(account)}>
            Archive account
          </Button>
          {account.hasTransactions ? null : (
            <Button type="button" variant="ghost" className="text-expense" onClick={() => onDelete(account)}>
              Delete account
            </Button>
          )}
        </div>
      ) : null}

      <SaveProblem
        error={s.saveError}
        action="save the account"
        onQueue={s.queue}
        onRetry={s.submit}
        onUseLatest={() => void s.takeLatest()}
        onKeepMine={() => void s.keepMine()}
      />
      <div className="flex flex-col gap-2">
        <Button type="submit" size="lg" className="w-full" disabled={s.save.isPending || (!!account && !dirty)}>
          {s.save.isPending ? (
            <>
              <Spinner /> Saving…
            </>
          ) : account ? (
            "Save changes"
          ) : (
            "Create account"
          )}
        </Button>
        <PendingHint pending={s.save.isPending} />
      </div>
    </form>
  );
}
