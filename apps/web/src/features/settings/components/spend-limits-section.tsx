import { useQuery } from "@tanstack/react-query";
import { amountInputValue, parseAmount } from "@trace/shared/money";
import type { Settings } from "@trace/shared/settings";
import { type FormEvent, useState } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Skeleton } from "@/components/ui/skeleton";
import { settingsQuery } from "@/lib/settings";
import { useSaveSettings } from "../hooks/use-save-settings";

/** "" clears the limit (null); otherwise paise, or undefined when the text is not an amount above zero. */
function limitFromText(text: string): number | null | undefined {
  if (!text.trim()) return null;
  const paise = parseAmount(text);
  return paise !== null && paise >= 1 ? paise : undefined;
}

const toText = (limit: number | null) => (limit === null ? "" : amountInputValue(limit));

/** Spend limits (issue #42): a daily and a weekly amount, typed in rupees, saved together. Empty clears one. */
export function SpendLimitsSection() {
  const query = useQuery(settingsQuery);
  if (query.isPending) return <Skeleton className="h-56 rounded-xl" />;
  if (query.isError) {
    return (
      <section className="flex flex-col items-start gap-3 rounded-xl bg-card p-5 ring-1 ring-line2">
        <InlineMessage warn message="Your spend limits didn't load. Check your connection and try again." />
        <Button variant="secondary" onClick={() => void query.refetch()}>
          Try again
        </Button>
      </section>
    );
  }
  return <LimitsForm settings={query.data} />;
}

function LimitsForm({ settings }: { settings: Settings }) {
  const save = useSaveSettings();
  const [daily, setDaily] = useState(toText(settings.dailyLimit));
  const [weekly, setWeekly] = useState(toText(settings.weeklyLimit));
  const [error, setError] = useState<string>();
  const dirty = daily !== toText(settings.dailyLimit) || weekly !== toText(settings.weeklyLimit);

  const submit = (e: FormEvent) => {
    e.preventDefault();
    const dailyLimit = limitFromText(daily);
    const weeklyLimit = limitFromText(weekly);
    if (dailyLimit === undefined || weeklyLimit === undefined) return setError("Enter an amount above zero, or leave it empty for no limit.");
    setError(undefined);
    save.mutate({ dailyLimit, weeklyLimit });
  };

  return (
    <form onSubmit={submit} className="flex flex-col gap-4 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="spend-limits">
      <div>
        <h2 id="spend-limits" className="text-headline">
          Spend limits
        </h2>
        <p className="text-footnote text-ink2">See on Overview how much is left today and this week. Leave empty for no limit.</p>
      </div>
      <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
        <LimitField id="daily-limit" label="Daily limit" value={daily} onChange={setDaily} />
        <LimitField id="weekly-limit" label="Weekly limit" value={weekly} onChange={setWeekly} />
      </div>
      <InlineMessage warn message={error ?? (save.isError ? save.error.message : undefined)} />
      <div>
        <Button type="submit" disabled={!dirty || save.isPending}>
          {save.isPending ? "Saving" : "Save limits"}
        </Button>
      </div>
    </form>
  );
}

function LimitField({ id, label, value, onChange }: { id: string; label: string; value: string; onChange: (value: string) => void }) {
  return (
    <div>
      <label htmlFor={id} className="text-subhead">
        {label}
      </label>
      <Input id={id} inputMode="decimal" placeholder="No limit" value={value} onChange={(e) => onChange(e.target.value.replace(/[^\d.]/g, ""))} className="tabular mt-1" />
    </div>
  );
}
