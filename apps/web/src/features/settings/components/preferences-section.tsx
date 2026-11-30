import { useQuery } from "@tanstack/react-query";
import { CURRENCIES, CURRENCY_NAMES, WEEK_STARTS, canonicalTimeZone, timeZoneLabel, timeZones } from "@trace/shared/settings";
import { useMemo } from "react";
import { Skeleton } from "@/components/ui/skeleton";
import { NativeSelect } from "@/components/ui/native-select";
import { cn } from "@/lib/utils";
import { settingsQuery } from "@/lib/settings";
import { useSaveSettings } from "../hooks/use-save-settings";

const symbol = (code: string) =>
  new Intl.NumberFormat("en-IN", { style: "currency", currency: code, currencyDisplay: "narrowSymbol" }).formatToParts(0).find((p) => p.type === "currency")?.value ?? code;

/** Currency and region (old web Settings): base currency, week start, time zone. Each saves on change. */
export function PreferencesSection() {
  const query = useQuery(settingsQuery);
  const save = useSaveSettings();
  const zones = useMemo(() => timeZones(query.data ? [query.data.timezone] : []), [query.data]);
  const device = canonicalTimeZone(Intl.DateTimeFormat().resolvedOptions().timeZone);

  if (query.isPending) return <Skeleton className="h-64 rounded-xl" />;
  if (query.isError) return null;
  const s = query.data;

  return (
    <section className="flex flex-col gap-5 rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="region">
      <h2 id="region" className="text-headline">
        Currency and region
      </h2>

      <fieldset>
        <legend className="text-subhead">Currency</legend>
        <p className="text-footnote text-ink2">{s.currencyLocked ? "Fixed once you have money in the app." : "Totals are counted in this currency."}</p>
        <div role="radiogroup" aria-label="Currency" className="mt-2 grid grid-cols-[repeat(auto-fill,minmax(6.5rem,1fr))] gap-2">
          {CURRENCIES.map((code) => (
            <button
              key={code}
              type="button"
              role="radio"
              aria-checked={s.baseCurrency === code}
              aria-label={CURRENCY_NAMES[code]}
              disabled={s.currencyLocked && s.baseCurrency !== code}
              onClick={() => save.mutate({ baseCurrency: code })}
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
        <legend className="text-subhead">Week starts on</legend>
        <div role="radiogroup" aria-label="Week starts on" className="mt-2 flex gap-1 rounded-full bg-card2 p-1">
          {WEEK_STARTS.map((d) => (
            <button
              key={d.value}
              type="button"
              role="radio"
              aria-checked={s.weekStartsOn === d.value}
              onClick={() => save.mutate({ weekStartsOn: d.value })}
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
        <p className="text-footnote text-ink2">Where your day starts, for today's and this week's totals.</p>
        <div className="mt-2">
          <NativeSelect
            id="timezone"
            value={s.timezone}
            onChange={(e) => save.mutate({ timezone: e.target.value })}
          >
            {zones.map((z) => (
              <option key={z} value={z}>
                {timeZoneLabel(z)}
              </option>
            ))}
          </NativeSelect>
        </div>
        {device && device !== s.timezone ? (
          <button type="button" onClick={() => save.mutate({ timezone: device })} className="mt-2 text-footnote text-link hover:underline">
            Use this device's: {timeZoneLabel(device)}
          </button>
        ) : null}
      </div>
    </section>
  );
}
