import { useQuery } from "@tanstack/react-query";
import { APP_CONTROL_KEYS, APP_CONTROLS, type AppControlKey } from "@trace/shared/app-config";
import { useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { cn } from "@/lib/utils";
import { adminConfigQuery } from "../api/admin-api";
import { useSaveAppControl } from "../hooks/use-save-app-control";
import { ConfirmChangeDialog } from "./confirm-change-dialog";

const dateTime = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short" });

type Pending = { key: AppControlKey; value: unknown; expectedUpdatedAt: number | null; label: string; message: string; action: string };

/**
 * Every app control as a choice (ADR 0020, 0021). Changes confirm first when
 * they affect what every user can do, and never overwrite a change someone
 * else made meanwhile.
 */
export function AppControlsPanel() {
  const { data, isPending, isError, error, refetch, isRefetching } = useQuery(adminConfigQuery);
  const save = useSaveAppControl();
  const [confirming, setConfirming] = useState<Pending | null>(null);

  if (isPending) {
    return (
      <div className="grid gap-4">
        <SkeletonCard label="Loading app controls" lines={3} />
        <SkeletonCard lines={3} />
      </div>
    );
  }
  if (isError || !data) {
    return (
      <section className="rounded-xl bg-card p-5 ring-1 ring-line2" aria-label="App controls">
        <CardError error={error} what="load app controls" onRetry={() => void refetch()} retrying={isRefetching} />
      </section>
    );
  }

  function choose(key: AppControlKey, value: unknown) {
    const control = APP_CONTROLS[key];
    const expectedUpdatedAt = data!.meta[key]?.updatedAt ?? null;
    const confirm = "confirm" in control ? control.confirm : undefined;
    if (confirm && confirm.value === value) {
      setConfirming({ key, value, expectedUpdatedAt, label: control.label, message: confirm.message, action: "Change it" });
      return;
    }
    save.mutate({ key, value, expectedUpdatedAt, label: control.label });
  }

  return (
    <section className="grid gap-4" aria-label="App controls">
      {APP_CONTROL_KEYS.map((key) => {
        const control = APP_CONTROLS[key];
        const current = data.config[key];
        const changed = data.meta[key];
        return (
          <div key={key} className="grid gap-3 rounded-xl bg-card p-5 ring-1 ring-line2">
            <div>
              <h2 id={`control-${key}`} className="text-headline">
                {control.label}
              </h2>
              <p className="mt-1 text-footnote text-ink2">{control.description}</p>
            </div>
            <div role="radiogroup" data-radio-focus aria-labelledby={`control-${key}`} className="grid grid-cols-2 gap-2 sm:max-w-md">
              {control.options.map((option) => (
                <button
                  key={String(option.value)}
                  type="button"
                  role="radio"
                  aria-checked={current === option.value}
                  disabled={save.isPending}
                  onClick={() => current !== option.value && choose(key, option.value)}
                  className={cn(
                    "rounded-lg px-3 py-2.5 text-footnote outline-none ring-1 transition-colors focus-visible:ring-3 focus-visible:ring-ring/40 disabled:opacity-60",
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
      <ConfirmChangeDialog
        change={confirming ? { title: `Change “${confirming.label}”?`, message: confirming.message, action: confirming.action } : null}
        onCancel={() => setConfirming(null)}
        onConfirm={() => {
          if (confirming) save.mutate(confirming);
          setConfirming(null);
        }}
      />
    </section>
  );
}
