import type { Account } from "@trace/shared/accounts";
import type { Category } from "@trace/shared/categories";
import { parseAmount } from "@trace/shared/money";
import type { Settings } from "@trace/shared/settings";
import { type FormEvent, useEffect, useRef, useState } from "react";
import { PendingHint } from "@/components/feedback/pending-hint";
import { SaveProblem } from "@/components/feedback/save-problem";
import { Button } from "@/components/ui/button";
import { Disclosure } from "@/components/ui/disclosure";
import { Spinner } from "@/components/ui/spinner";
import { useFocusFirstError } from "@/hooks/use-focus-first-error";
import { usePlanSetupSave } from "@/hooks/use-plan-setup-save";
import { useReportDirty } from "@/hooks/use-report-dirty";
import { missingPlanDefaults, savingsCandidates } from "@trace/shared/plan-buckets";
import { type SetupErrors, type SetupValues, setupFrom, setupWrites, startSplitLine } from "@/utils/plan-setup";
import { BucketList } from "./bucket-list";
import { OwnAmountsFields } from "./own-amounts-fields";
import { SavingsAccountsList } from "./savings-accounts-list";
import { SplitPicker } from "./split-picker";
import { TakeHomeField } from "./take-home-field";

type Saved = { settings: Settings; categories: readonly Category[]; accounts: readonly Account[] };

/**
 * "Plan your month" in one sheet: take-home pay, the split, the categories' buckets and the accounts that count as
 * savings, saved together with "Start planning" (or "Save plan" once a plan exists). The first time it asks only the
 * pay, with the rest under "Choose the details". Errors sit at their fields and focus moves to the first; a failed
 * save keeps everything typed.
 */
export function PlanSetupForm({ saved, average, focus, onDone, onDirtyChange }: { saved: Saved; average: number | null; focus?: "weekly"; onDone: () => void; onDirtyChange?: (dirty: boolean) => void }) {
  const [initial] = useState(() => setupFrom(saved.settings, saved.categories, saved.accounts));
  const [values, setValues] = useState<SetupValues>(initial);
  const [errors, setErrors] = useState<SetupErrors>({});
  const [attempt, setAttempt] = useState(0);
  const form = useRef<HTMLFormElement>(null);
  useFocusFirstError(form, attempt);
  // Runs when the form appears (the sheet is lazy and its data may still be loading), before the dialog's own autofocus.
  useEffect(() => {
    if (focus !== "weekly") return;
    const field = form.current?.querySelector<HTMLElement>("#plan-weekly");
    field?.focus();
    field?.scrollIntoView({ block: "center" });
  }, [focus]);
  const first = saved.settings.monthlyIncome === null && saved.settings.split === null;
  const save = usePlanSetupSave({ first, onSaved: onDone });
  const dirty = values !== initial;
  useReportDirty(dirty && !save.isSuccess, onDirtyChange);

  const set = (next: Partial<SetupValues>) => setValues((v) => ({ ...v, ...next }));
  const income = parseAmount(values.income);
  const startLine = startSplitLine(values);

  function submit(e?: FormEvent) {
    e?.preventDefault();
    if (save.isPending) return;
    const result = setupWrites(values, saved);
    if (!result.ok) {
      setErrors(result.errors);
      setAttempt((n) => n + 1);
      return;
    }
    setErrors({});
    const { writes } = result;
    // Nothing changed: nothing to send.
    if (!writes.settings && !writes.buckets && !writes.accounts.length) return onDone();
    save.mutate(writes);
  }

  const details = (
    <>
      <SplitPicker
        choice={values.choice}
        custom={values.custom}
        income={income !== null && income > 0 ? income : average}
        error={errors.split}
        onChoice={(choice) => {
          set({ choice });
          setErrors((e) => ({ ...e, split: undefined }));
        }}
        onCustom={(custom) => {
          set({ custom });
          if (errors.split) setErrors((e) => ({ ...e, split: undefined }));
        }}
      />
      <BucketList
        categories={saved.categories}
        buckets={values.buckets}
        onChange={(id, bucket) => set({ buckets: new Map(values.buckets).set(id, bucket) })}
        missing={missingPlanDefaults(saved.categories)}
        addDefaults={values.addDefaults}
        onAddDefaults={(addDefaults) => set({ addDefaults })}
      />
      <SavingsAccountsList accounts={savingsCandidates(saved.accounts)} values={values.savings} onChange={(id, on) => set({ savings: new Map(values.savings).set(id, on) })} />
      <OwnAmountsFields
        daily={values.daily}
        weekly={values.weekly}
        errors={errors}
        onDaily={(daily) => {
          set({ daily });
          if (errors.daily) setErrors((e) => ({ ...e, daily: undefined }));
        }}
        onWeekly={(weekly) => {
          set({ weekly });
          if (errors.weekly) setErrors((e) => ({ ...e, weekly: undefined }));
        }}
      />
    </>
  );

  return (
    <form ref={form} onSubmit={submit} noValidate className="flex flex-col gap-6">
      <TakeHomeField
        value={values.income}
        error={errors.income}
        average={average}
        onChange={(income) => {
          set({ income });
          if (errors.income) setErrors((e) => ({ ...e, income: undefined }));
        }}
      />
      {first ? (
        <>
          {startLine ? <p className="text-footnote text-ink2">{startLine}</p> : null}
          <Disclosure label="Choose the details (optional)" forceOpen={focus === "weekly" || !!(errors.split || errors.daily || errors.weekly)}>
            {details}
          </Disclosure>
        </>
      ) : (
        details
      )}
      <SaveProblem error={save.error} action="save your plan" onRetry={() => submit()} />
      <div className="flex flex-col gap-2">
        <Button type="submit" size="lg" className="w-full">
          {save.isPending ? <Spinner /> : null}
          {first ? "Start planning" : "Save plan"}
        </Button>
        <PendingHint pending={save.isPending} />
      </div>
    </form>
  );
}
