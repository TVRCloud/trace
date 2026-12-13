import type { DetailRow } from "../utils/audit-entries";

/** One side (before or after) of an entry as label and value rows. */
export function AuditSide({ heading, rows }: { heading: string; rows: DetailRow[] }) {
  return (
    <div className="min-w-0">
      <h3 className="mb-1 text-footnote font-semibold text-ink2">{heading}</h3>
      {rows.length === 0 ? (
        <p className="text-footnote text-ink3">Nothing recorded</p>
      ) : (
        <dl className="grid grid-cols-[auto_minmax(0,1fr)] gap-x-3 gap-y-1 text-footnote">
          {rows.map((r) => (
            <div key={r.label} className="col-span-2 grid grid-cols-subgrid">
              <dt className="text-ink2">{r.label}</dt>
              <dd className="break-words">{r.value}</dd>
            </div>
          ))}
        </dl>
      )}
    </div>
  );
}
