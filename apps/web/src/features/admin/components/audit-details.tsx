import type { AuditEntry } from "../api/admin-api";
import { auditDetails } from "../utils/audit-entries";
import { AuditSide } from "./audit-side";

/** What an entry recorded, before and after, as plain rows. Anything that looks like a secret is left out, and message text is never logged in the first place. */
export function AuditDetails({ entry }: { entry: AuditEntry }) {
  const { before, after } = auditDetails(entry);
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
      <AuditSide heading="Before" rows={before} />
      <AuditSide heading="After" rows={after} />
      {entry.requestId ? (
        <p className="text-footnote text-ink3 sm:col-span-2">
          Reference <span className="font-mono">{entry.requestId}</span>
        </p>
      ) : null}
    </div>
  );
}
