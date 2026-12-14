import { AUDIT_ACTIONS } from "@trace/shared/admin";
import { NativeSelect } from "@/components/ui/native-select";
import type { AuditFilters } from "../api/admin-api";
import { AdminToolbar } from "./admin-toolbar";

/** Filter the loaded entries by what happened and who did it. */
export function AuditFilterBar({ value, onChange, actors }: { value: AuditFilters; onChange: (next: AuditFilters) => void; actors: { id: string; name: string }[] }) {
  return (
    <AdminToolbar aria-label="Filter activity">
      <label htmlFor="audit-action" className="sr-only">
        What happened
      </label>
      <NativeSelect id="audit-action" variant="pill" value={value.action} onChange={(e) => onChange({ ...value, action: e.target.value as AuditFilters["action"] })}>
        <option value="">Any action</option>
        {Object.entries(AUDIT_ACTIONS).map(([key, label]) => (
          <option key={key} value={key}>
            {label}
          </option>
        ))}
      </NativeSelect>
      <label htmlFor="audit-actor" className="sr-only">
        Who did it
      </label>
      <NativeSelect id="audit-actor" variant="pill" value={value.actor} onChange={(e) => onChange({ ...value, actor: e.target.value })}>
        <option value="">Anyone</option>
        <option value="none">Unknown (system)</option>
        {actors.map((a) => (
          <option key={a.id} value={a.id}>
            {a.name}
          </option>
        ))}
      </NativeSelect>
    </AdminToolbar>
  );
}
