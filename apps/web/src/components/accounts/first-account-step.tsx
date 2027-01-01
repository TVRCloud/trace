import { type AccountFormValues, type FormErrors, emptyAccountForm, fieldForIssue, toCreateInput } from "@trace/shared/account-form";
import { autoAccountColor } from "@trace/shared/account-colour";
import { ACCOUNT_NAME_MAX, type Account } from "@trace/shared/accounts";
import { guessInstitution } from "@trace/shared/institutions";
import { formatMoney } from "@trace/shared/money";
import { Banknote, CreditCard, Landmark, type LucideIcon } from "lucide-react";
import { useRef, useState } from "react";
import { PendingHint } from "@/components/feedback/pending-hint";
import { SaveProblem } from "@/components/feedback/save-problem";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { useFocusFirstError } from "@/hooks/use-focus-first-error";
import { useReportDirty } from "@/hooks/use-report-dirty";
import { useSaveAccount } from "@/hooks/use-save-account";
import { ApiError } from "@/lib/api-error";
import { cn } from "@/lib/utils";

type Kind = "bank" | "cash" | "credit_card";

const CHOICES: { type: Kind; icon: LucideIcon; title: string; note: string; placeholder: string }[] = [
  { type: "bank", icon: Landmark, title: "Bank account", note: "SBI, HDFC and so on", placeholder: "My bank" },
  { type: "cash", icon: Banknote, title: "Cash", note: "Money in your wallet", placeholder: "Cash" },
  { type: "credit_card", icon: CreditCard, title: "Credit card", note: "You pay the bill later", placeholder: "My card" },
];

const AMOUNT_TEXT = /^\d{0,9}(\.\d{0,2})?$/;

/**
 * Shown instead of a new payment or bill while the person has no account: where the money is, its name and roughly how
 * much. The save puts the account in the accounts list, so the form around it then carries on with it.
 */
export function FirstAccountStep({ then, accounts, onDirtyChange }: { then: "payment" | "bill"; accounts: readonly Account[]; onDirtyChange?: (dirty: boolean) => void }) {
  const [type, setType] = useState<Kind>("bank");
  // Null until typed: cash is then called "Cash", the others start blank.
  const [typedName, setTypedName] = useState<string | null>(null);
  const [balance, setBalance] = useState("");
  const [errors, setErrors] = useState<FormErrors>({});
  const [attempt, setAttempt] = useState(0);
  const [saveError, setSaveError] = useState<unknown>(null);
  const formRef = useRef<HTMLFormElement>(null);
  const save = useSaveAccount();
  useFocusFirstError(formRef, attempt);
  useReportDirty((typedName !== null || balance !== "" || type !== "bank") && !save.isSuccess, onDirtyChange);

  const choice = CHOICES.find((c) => c.type === type)!;
  const name = typedName ?? (type === "cash" ? "Cash" : "");
  const card = type === "credit_card";

  function showErrors(next: FormErrors) {
    setErrors(next);
    setAttempt((n) => n + 1);
  }

  async function submit(e?: React.FormEvent) {
    e?.preventDefault();
    if (save.isPending) return;
    setSaveError(null);
    const values: AccountFormValues = {
      ...emptyAccountForm(type),
      name,
      balance,
      color: autoAccountColor(accounts),
      institution: type === "cash" ? null : guessInstitution(name),
    };
    const parsed = toCreateInput(values, save.createId);
    if (!parsed.ok) return showErrors(parsed.errors);
    setErrors({});
    try {
      await save.mutateAsync({ kind: "create", input: parsed.input });
    } catch (error) {
      if (error instanceof ApiError && error.issues.length) {
        const next: FormErrors = {};
        for (const issue of error.issues) {
          const field = fieldForIssue(issue.path);
          if (field === "name" || field === "balance") next[field] = issue.message;
        }
        if (Object.keys(next).length) return showErrors(next);
      }
      setSaveError(error);
    }
  }

  return (
    <form ref={formRef} onSubmit={submit} noValidate className="flex flex-col gap-4">
      <div>
        <h3 id="first-account-title" className="text-headline">
          First, where is your money?
        </h3>
        <p className="text-body-sm text-ink2">You only do this once. Then you add the {then}.</p>
      </div>
      <div role="radiogroup" aria-labelledby="first-account-title" className="flex flex-col gap-2">
        {CHOICES.map((c) => {
          const on = c.type === type;
          return (
            <button
              key={c.type}
              type="button"
              role="radio"
              aria-checked={on}
              onClick={() => {
                setType(c.type);
                setErrors({});
              }}
              className={cn(
                "flex min-h-14 items-center gap-3 rounded-md bg-card2 px-4 py-2.5 text-left ring-1 outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
                on ? "ring-[1.5px] ring-link/70" : "ring-line2 hover:ring-line",
              )}
            >
              <c.icon className={cn("size-5 shrink-0", on ? "text-link" : "text-ink2")} aria-hidden="true" />
              <span className="min-w-0">
                <span className="block text-subhead">{c.title}</span>
                <span className="block text-footnote text-ink2">{c.note}</span>
              </span>
            </button>
          );
        })}
      </div>
      <div className="flex flex-col gap-1.5">
        <label htmlFor="first-account-name" className="text-footnote text-ink2">
          Name
        </label>
        <Input
          id="first-account-name"
          autoComplete="off"
          maxLength={ACCOUNT_NAME_MAX}
          placeholder={choice.placeholder}
          value={name}
          onChange={(e) => {
            setTypedName(e.target.value);
            setErrors((x) => ({ ...x, name: undefined }));
          }}
          aria-invalid={!!errors.name}
          aria-describedby={errors.name ? "first-account-name-error" : undefined}
        />
        {errors.name ? (
          <p id="first-account-name-error" role="alert" className="text-footnote text-expense">
            {errors.name}
          </p>
        ) : null}
      </div>
      <div className="flex flex-col gap-1.5">
        <label htmlFor="first-account-balance" className="text-footnote text-ink2">
          {card ? "How much do you owe on it now?" : "How much is in it now?"}
        </label>
        <Input
          id="first-account-balance"
          inputMode="decimal"
          autoComplete="off"
          placeholder={formatMoney(0, { whole: true })}
          value={balance}
          onChange={(e) => {
            const text = e.target.value.replace(/[^\d.]/g, "");
            if (!AMOUNT_TEXT.test(text)) return;
            setBalance(text);
            setErrors((x) => ({ ...x, balance: undefined }));
          }}
          aria-invalid={!!errors.balance}
          aria-describedby={errors.balance ? "first-account-balance-error" : "first-account-balance-hint"}
          className="tabular"
        />
        {errors.balance ? (
          <p id="first-account-balance-error" role="alert" className="text-footnote text-expense">
            {errors.balance}
          </p>
        ) : (
          <p id="first-account-balance-hint" className="text-footnote text-ink2">
            A rough amount is fine. You can change it later.
          </p>
        )}
      </div>
      <SaveProblem error={saveError} action="save the account" onRetry={() => void submit()} />
      <Button type="submit" size="lg" disabled={save.isPending}>
        {save.isPending ? <Spinner /> : null}
        Next: add the {then}
      </Button>
      <PendingHint pending={save.isPending} />
    </form>
  );
}
