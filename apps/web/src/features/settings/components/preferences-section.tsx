import { useQuery } from "@tanstack/react-query";
import { CURRENCIES, CURRENCY_NAMES, WEEK_STARTS, canonicalTimeZone, timeZoneLabel, timeZones } from "@trace/shared/settings";
import { useMemo } from "react";
import { CardError } from "@/components/feedback/card-error";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { NativeSelect } from "@/components/ui/native-select";
import { Spinner } from "@/components/ui/spinner";
import { useDelayedLoading } from "@/hooks/use-delayed-loading";
import { cn } from "@/lib/utils";
import { settingsQuery } from "@/lib/settings";
import { useSaveSettings } from "../hooks/use-save-settings";

const symbol = (code: string) =>
  new Intl.NumberFormat("en-IN", { style: "currency", currency: code, currencyDisplay: "narrowSymbol" }).formatToParts(0).find((p) => p.type === "currency")?.value ?? code;

/** A spinner beside a control's label while its change saves (after 300 ms, so quick saves show nothing). */
function Saving({ active }: { active: boolean }) {
  const shown = useDelayedLoading(active);
  return shown ? <Spinner className="ml-2 inline size-3.5 align-middle text-ink2" aria-label="Saving" /> : null;
}

/**
 * Currency and region (old web Settings): base currency, week start, time
 * zone. Each saves on change; the control being saved shows it and waits.
 * If settings didn't load, the card says so with Retry: never defaults
 * dressed up as your settings.
 */
export function PreferencesSection() {
  const query = useQuery(settingsQuery);
  const save = useSaveSettings();
  const zones = useMemo(() => timeZones(query.data ? [query.data.timezone] : []), [query.data]);
  const device = canonicalTimeZone(Intl.DateTimeFormat().resolvedOptions().timeZone);
  // One save at a time: a tap while one runs is ignored, and the control keeps focus (disabling it would drop focus).
  const change = (input: Parameters<typeof save.mutate>[0]) => {
    if (!save.isPending) save.mutate(input);
  };
  const saving = (key: "baseCurrency" | "weekStartsOn" | "timezone") => save.isPending && save.variables?.[key] !== undefined;

  if (query.isPending) return <SkeletonCard label="Loading currency and region" lines={5} className="rounded-lg" />;
  if (query.isError) {
    return (
      <section className="flex flex-col gap-3 rounded-lg bg-card p-5 ring-1 ring-line2" aria-labelledby="region">
        <h2 id="region" tabIndex={-1} className="scroll-mt-6 text-headline outline-none">
          Currency and region
        </h2>
        <CardError error={query.error} what="load your currency and region" onRetry={() => void query.refetch()} retrying={query.isRefetching} />
      </section>
    );
  }
  const s = query.data;

  return (
    <section className="flex flex-col gap-5 rounded-lg bg-card p-5 ring-1 ring-line2" aria-labelledby="region">
      <h2 id="region" tabIndex={-1} className="scroll-mt-6 text-headline outline-none">
        Currency and region
      </h2>

      <fieldset>
        <legend className="text-subhead">
          Currency
          <Saving active={saving("baseCurrency")} />
        </legend>
        <p className="text-footnote text-ink2">{s.currencyLocked ? "Fixed once you have money in the app." : "Totals are counted in this currency."}</p>
        <div role="radiogroup" data-radio-focus aria-label="Currency" aria-busy={saving("baseCurrency")} className="mt-2 grid grid-cols-4 xl:grid-cols-7 gap-2">
          {CURRENCIES.map((code) => (
            <button
              key={code}
              type="button"
              role="radio"
              aria-checked={s.baseCurrency === code}
              aria-label={CURRENCY_NAMES[code]}
              disabled={s.currencyLocked && s.baseCurrency !== code}
              onClick={() => change({ baseCurrency: code })}
              className={cn(
                "flex flex-col items-start rounded-md p-3 text-left ring-1 outline-none transition-colors focus-visible:ring-3 focus-visible:ring-ring/40 disabled:opacity-50",
                s.baseCurrency === code ? "bg-card2 ring-link/60" : "ring-line2 hover:bg-card2",
              )}
            >
              <span className="font-display text-title3">{symbol(code)}</span>
              <span className="text-footnote text-ink2">{code}</span>
            </button>
          ))}
        </div>
      </fieldset>

      <fieldset>
        <legend className="text-subhead">
          Week starts on
          <Saving active={saving("weekStartsOn")} />
        </legend>
        <div role="radiogroup" data-radio-focus aria-label="Week starts on" aria-busy={saving("weekStartsOn")} className="mt-2 flex gap-1 rounded-full bg-card2 p-1">
          {WEEK_STARTS.map((d) => (
            <button
              key={d.value}
              type="button"
              role="radio"
              aria-checked={s.weekStartsOn === d.value}
              onClick={() => change({ weekStartsOn: d.value })}
              className={cn(
                "h-9 flex-1 rounded-full text-footnote font-semibold outline-none focus-visible:ring-3 focus-visible:ring-ring/40",
                s.weekStartsOn === d.value ? "bg-primary text-primary-foreground" : "text-ink2 hover:text-ink",
              )}
            >
              {d.label}
            </button>
          ))}
        </div>
      </fieldset>

      <div>
        <label htmlFor="timezone" className="text-subhead">
          Time zone
        </label>
        <Saving active={saving("timezone")} />
        <p className="text-footnote text-ink2">Where your day starts, for today's and this week's totals.</p>
        <div className="mt-2">
          <NativeSelect
            id="timezone"
            value={s.timezone}
            aria-busy={saving("timezone")}
            onChange={(e) => change({ timezone: e.target.value })}
          >
            {zones.map((z) => (
              <option key={z} value={z}>
                {timeZoneLabel(z)}
              </option>
            ))}
          </NativeSelect>
        </div>
        {device && device !== s.timezone ? (
          <button type="button" onClick={() => change({ timezone: device })} className="mt-2 text-footnote text-link hover:underline">
            Use this device's: {timeZoneLabel(device)}
          </button>
        ) : null}
      </div>
    </section>
  );
}
