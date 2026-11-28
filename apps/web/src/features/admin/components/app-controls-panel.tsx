import { useQuery } from "@tanstack/react-query";
import { APP_CONTROL_KEYS, APP_CONTROLS, type AppControlKey } from "@trace/shared";
import { useState } from "react";
import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";
import { adminConfigQuery } from "../api/admin-api";
import { useSaveAppControl } from "../hooks/use-save-app-control";
import { useStepUp } from "../hooks/use-step-up";
import { ConfirmChangeDialog } from "./confirm-change-dialog";
import { StepUpDialog } from "./step-up-dialog";

const dateTime = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short" });

type Pending = { key: AppControlKey; value: unknown; expectedUpdatedAt: number | null; label: string; message: string; action: string };

/**
 * Every app control as a choice (ADR 0020, 0021). Changes ask for the
 * password once per 10 minutes, confirm first when they affect what every
 * user can do, and never overwrite a change someone else made meanwhile.
 */
export function AppControlsPanel() {
  const { data, isPending, isError, refetch } = useQuery(adminConfigQuery);
  const { run, dialog } = useStepUp();
  const save = useSaveAppControl(run);
  const [confirming, setConfirming] = useState<Pending | null>(null);

  if (isPending) return <Skeleton className="h-64 rounded-xl" aria-label="Loading app controls" />;
  if (isError || !data) {
    return (
      <section role="alert" className="rounded-xl bg-card p-5 text-body-sm text-ink2 ring-1 ring-line2">
        Couldn't load app controls.{" "}
        <button type="button" className="font-semibold text-link underline-offset-4 hover:underline" onClick={() => void refetch()}>
          Try again
        </button>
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
            <div role="radiogroup" aria-labelledby={`control-${key}`} className="grid grid-cols-2 gap-2 sm:max-w-md">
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
      <StepUpDialog {...dialog} />
    </section>
  );
}
