import { useQuery } from "@tanstack/react-query";
import { APP_CONTROL_KEYS, APP_CONTROLS, type AppControlKey } from "@trace/shared/app-config";
import { Clock } from "lucide-react";
import { useState } from "react";
import { CardError } from "@/components/feedback/card-error";
import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { adminAuditQuery, adminConfigQuery } from "../api/admin-api";
import { dashboardQuery } from "../api/admin-dashboard-api";
import { useSaveAppControl } from "../hooks/use-save-app-control";
import { lastChanger } from "../utils/audit-entries";
import { relativeTime } from "../utils/relative-time";
import { Card } from "@/components/layout/card";
import { StatTile } from "@/components/layout/stat-tile";
import { ConfirmChangeDialog } from "./confirm-change-dialog";
import { ControlRow } from "./control-row";

type Pending = { key: AppControlKey; value: unknown; expectedUpdatedAt: number | null; label: string; message: string; action: string };

/**
 * Every app control as a row (ADR 0020, 0021). A change that affects what every user can do confirms first, and no
 * change overwrites one made by someone else meanwhile. Who changed it comes from the activity log (best effort).
 */
export function AppControlsPanel() {
  const { data, isPending, isError, error, refetch, isRefetching } = useQuery(adminConfigQuery);
  // Only control changes, newest first: enough to name who last changed each control.
  const audit = useQuery(adminAuditQuery({ action: "config.change", actor: "" }, 100));
  const save = useSaveAppControl();
  const dash = useQuery(dashboardQuery);
  const last = dash.data?.lastConfigChange;
  const [confirming, setConfirming] = useState<Pending | null>(null);

  if (isPending) return <SkeletonCard label="Loading app controls" lines={4} />;
  if (isError || !data) {
    return (
      <Card aria-label="App controls">
        <CardError error={error} what="load app controls" onRetry={() => void refetch()} retrying={isRefetching} />
      </Card>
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
    <div className="grid gap-4.5">
      <div className="grid grid-cols-[repeat(auto-fit,minmax(min(100%,14rem),20rem))] gap-4.5">
        <StatTile
          icon={Clock}
          label="Last changed"
          value={last ? relativeTime(last.at, Date.now()) : dash.isPending ? "" : "Never"}
          note={last ? (last.by ? `By ${last.by.name}` : "By a removed account") : "No control has been changed"}
          state={dash.isPending ? "loading" : dash.isError ? "error" : "ready"}
          onRetry={() => void dash.refetch()}
        />
      </div>
      <Card padding="none" aria-label="App controls" className="divide-y divide-line2">
        {APP_CONTROL_KEYS.map((key) => {
          const changed = data.meta[key];
          const by = audit.data ? lastChanger(audit.data.entries, key) : null;
          return <ControlRow key={key} controlKey={key} current={data.config[key]} changedAt={changed?.updatedAt ?? null} changedBy={by?.name ?? null} disabled={save.isPending} onChoose={(value) => choose(key, value)} />;
        })}
        <ConfirmChangeDialog
          change={confirming ? { title: `Change “${confirming.label}”?`, message: confirming.message, action: confirming.action } : null}
          onCancel={() => setConfirming(null)}
          onConfirm={() => {
            if (confirming) save.mutate(confirming);
            setConfirming(null);
          }}
        />
      </Card>
    </div>
  );
}
