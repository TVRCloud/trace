import { useQuery } from "@tanstack/react-query";
import { amountInputValue } from "@trace/shared/money";
import type { Settings } from "@trace/shared/settings";
import { CircleAlert } from "lucide-react";
import { type FormEvent, useRef, useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { PendingHint } from "@/components/feedback/pending-hint";
import { SaveProblem } from "@/components/feedback/save-problem";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { useFocusFirstError } from "@/hooks/use-focus-first-error";
import { ApiError } from "@/lib/api-error";
import { settingsQuery } from "@/lib/settings";
import { useSaveSettings } from "../hooks/use-save-settings";
import { type LimitErrors, limitErrorsFromIssues, parseLimits } from "../utils/spend-limits";

const toText = (limit: number | null) => (limit === null ? "" : amountInputValue(limit));

/** Spend limits (issue #42): a daily and a weekly amount, typed in rupees, saved together. Empty clears one. */
export function SpendLimitsSection() {
  const query = useQuery(settingsQuery);
  if (query.isPending) return <SkeletonCard label="Loading spend limits" lines={3} />;
  if (query.isError) {
    return (
      <section className="flex flex-col gap-3 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="spend-limits">
        <h2 id="spend-limits" className="text-headline">
          Spend limits
        </h2>
        <CardError error={query.error} what="load your spend limits" onRetry={() => void query.refetch()} retrying={query.isRefetching} />
      </section>
    );
  }
  return <LimitsForm settings={query.data} />;
}

/** The form: errors under their field (aria-invalid, focus moves to the first), other failures once, inline (no toast). */
function LimitsForm({ settings }: { settings: Settings }) {
  const save = useSaveSettings({ inline: true });
  const form = useRef<HTMLFormElement>(null);
  const [daily, setDaily] = useState(toText(settings.dailyLimit));
  const [weekly, setWeekly] = useState(toText(settings.weeklyLimit));
  const [errors, setErrors] = useState<LimitErrors>({});
  const [failed, setFailed] = useState<unknown>(null);
  const [attempt, setAttempt] = useState(0);
  useFocusFirstError(form, attempt);
  const dirty = daily !== toText(settings.dailyLimit) || weekly !== toText(settings.weeklyLimit);

  async function send() {
    const parsed = parseLimits(daily, weekly);
    if (!parsed.ok) {
      setErrors(parsed.errors);
      setAttempt((n) => n + 1);
      return;
    }
    setErrors({});
    setFailed(null);
    try {
      await save.mutateAsync(parsed.input);
    } catch (error) {
      const fields = error instanceof ApiError ? limitErrorsFromIssues(error.issues) : {};
      if (Object.keys(fields).length) {
        setErrors(fields);
        setAttempt((n) => n + 1);
      } else setFailed(error);
    }
  }

  const submit = (e: FormEvent) => {
    e.preventDefault();
    if (!save.isPending) void send();
  };

  const queue = () => {
    const parsed = parseLimits(daily, weekly);
    if (!parsed.ok) return;
    save.queue(parsed.input);
    setFailed(null);
  };

  return (
    <form ref={form} onSubmit={submit} noValidate className="flex flex-col gap-4 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="spend-limits">
      <div>
        <h2 id="spend-limits" className="text-headline">
          Spend limits
        </h2>
        <p className="text-footnote text-ink2">See on Overview how much is left today and this week. A daily limit is used there instead of your plan's per-day figure. Leave empty for no limit.</p>
      </div>
      <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
        <LimitField
          id="daily-limit"
          label="Daily limit"
          value={daily}
          error={errors.dailyLimit}
          onChange={(v) => {
            setDaily(v);
            if (errors.dailyLimit) setErrors((e) => ({ ...e, dailyLimit: undefined }));
          }}
        />
        <LimitField
          id="weekly-limit"
          label="Weekly limit"
          value={weekly}
          error={errors.weeklyLimit}
          onChange={(v) => {
            setWeekly(v);
            if (errors.weeklyLimit) setErrors((e) => ({ ...e, weeklyLimit: undefined }));
          }}
        />
      </div>
      <SaveProblem error={failed} action="save your spend limits" onQueue={queue} onRetry={() => void send()} />
      <div className="flex flex-col items-start gap-2">
        {/* Enabled while there are changes: a disabled button would hide why nothing happens (states.md section 9). */}
        <Button type="submit" disabled={!dirty && !failed}>
          {save.isPending ? <Spinner /> : null}
          Save limits
        </Button>
        <PendingHint pending={save.isPending} />
      </div>
    </form>
  );
}

function LimitField({ id, label, value, error, onChange }: { id: string; label: string; value: string; error?: string; onChange: (value: string) => void }) {
  return (
    <div>
      <label htmlFor={id} className="text-subhead">
        {label}
      </label>
      <Input
        id={id}
        inputMode="decimal"
        placeholder="No limit"
        value={value}
        aria-invalid={!!error}
        aria-describedby={error ? `${id}-error` : undefined}
        onChange={(e) => onChange(e.target.value.replace(/[^\d.]/g, ""))}
        className="tabular mt-1"
      />
      {error ? (
        <p id={`${id}-error`} className="mt-1 flex items-start gap-1.5 text-footnote text-expense">
          <CircleAlert className="mt-0.5 size-3.5 shrink-0" aria-hidden="true" />
          {error}
        </p>
      ) : null}
    </div>
  );
}
