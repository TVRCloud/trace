import { useQuery } from "@tanstack/react-query";
import { APP_CONTROL_KEYS, APP_CONTROLS, type AppControlKey } from "@trace/shared";
import { SlidersHorizontal } from "lucide-react";
import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";
import { adminConfigQuery } from "../api/admin-config";
import { useSaveAppControl } from "../hooks/use-save-app-control";

const dateTime = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short" });

/**
 * App controls (ADR 0020), shown in Settings to admins only: one choice per
 * control from APP_CONTROLS, with when it last changed. Non-admins never see
 * the section (the API answers 403 and the query returns null).
 */
export function AppControls() {
  const { data, isPending, isError, refetch } = useQuery(adminConfigQuery);
  const save = useSaveAppControl();

  if (isPending) return <Skeleton className="h-48 rounded-xl" aria-label="Loading app controls" />;
  if (isError) {
    return (
      <section role="alert" className="rounded-xl bg-card p-5 text-body-sm text-ink2 ring-1 ring-line2">
        Couldn't load app controls.{" "}
        <button type="button" className="font-semibold text-link underline-offset-4 hover:underline" onClick={() => void refetch()}>
          Try again
        </button>
      </section>
    );
  }
  if (!data) return null;

  return (
    <section className="rounded-xl bg-card p-5 ring-1 ring-line2" aria-labelledby="app-controls">
      <div className="flex items-center gap-2">
        <SlidersHorizontal className="size-5 text-link" aria-hidden="true" />
        <h2 id="app-controls" className="text-headline">
          App controls
        </h2>
        <span className="ml-auto rounded-full bg-card2 px-2.5 py-0.5 text-caption2 text-ink2">Admin</span>
      </div>
      <p className="mt-1 text-footnote text-ink2">Changes reach every app within a minute.</p>
      <div className="mt-4 grid gap-5">
        {APP_CONTROL_KEYS.map((key: AppControlKey) => {
          const control = APP_CONTROLS[key];
          const current = data.config[key];
          const changed = data.meta[key];
          return (
            <div key={key} className="grid gap-2">
              <div>
                <p id={`control-${key}`} className="text-subhead">
                  {control.label}
                </p>
                <p className="text-footnote text-ink2">{control.description}</p>
              </div>
              <div role="radiogroup" aria-labelledby={`control-${key}`} className="grid grid-cols-2 gap-2 sm:max-w-md">
                {control.options.map((option) => (
                  <button
                    key={String(option.value)}
                    type="button"
                    role="radio"
                    aria-checked={current === option.value}
                    disabled={save.isPending}
                    onClick={() => current !== option.value && save.mutate({ key, value: option.value, label: control.label })}
                    className={cn(
                      "rounded-lg px-3 py-2.5 text-footnote outline-none ring-1 transition-colors focus-visible:ring-3 focus-visible:ring-ring/40",
                      current === option.value ? "bg-card2 font-semibold text-ink ring-ink/20" : "text-ink2 ring-line2 hover:bg-card2",
                    )}
                  >
                    {option.label}
                  </button>
                ))}
              </div>
              <p className="text-caption2 text-ink3">{changed ? `Changed ${dateTime.format(changed.updatedAt)}` : "Default, never changed"}</p>
            </div>
          );
        })}
      </div>
    </section>
  );
}
