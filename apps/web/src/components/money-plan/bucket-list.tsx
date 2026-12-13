import { ChevronDown } from "lucide-react";
import { useId, useState } from "react";
import type { Category } from "@trace/shared/categories";
import type { Bucket } from "@trace/shared/money-plan-schemas";
import { CategoryToken } from "@/components/brand/category-token";
import { cn } from "@/lib/utils";
import { BUCKET_COLORS, BUCKET_LABELS, PLAN_DEFAULTS, categoriesByBucket } from "@trace/shared/plan-buckets";
import { shortList } from "@trace/shared/plan-breakdown";
import type { PlanDefault } from "@/utils/plan-setup";
import { BucketChoice } from "./bucket-choice";

/**
 * "Check your categories": closed, one line per bucket ("Need: Rent, Groceries, Bills, +5"); open, each spending
 * category with Need / Want / Savings / Not sorted. Investments and EMI are offered (never added silently) to people
 * who lack them.
 */
export function BucketList({
  categories,
  buckets,
  onChange,
  missing,
  addDefaults,
  onAddDefaults,
}: {
  categories: readonly Category[];
  buckets: ReadonlyMap<string, Bucket | null>;
  onChange: (id: string, bucket: Bucket | null) => void;
  missing: readonly (typeof PLAN_DEFAULTS)[number][];
  addDefaults: readonly PlanDefault[];
  onAddDefaults: (next: PlanDefault[]) => void;
}) {
  const [open, setOpen] = useState(false);
  const listId = useId();
  const current = categories.map((c) => ({ ...c, bucket: buckets.get(c.id) ?? null }));
  const groups = categoriesByBucket(current);
  const count = groups.reduce((n, g) => n + g.items.length, 0);
  const allAdded = missing.every((m) => addDefaults.includes(m.id));

  return (
    <section className="flex flex-col gap-2" aria-labelledby={`${listId}-title`}>
      <button
        type="button"
        aria-expanded={open}
        aria-controls={listId}
        onClick={() => setOpen((o) => !o)}
        className="-mx-2 flex items-center gap-2 rounded-md px-2 py-1.5 text-left outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
      >
        <span id={`${listId}-title`} className="flex-1 text-subhead">
          Check your categories
        </span>
        <span className="tabular text-footnote text-ink2">{count}</span>
        <ChevronDown className={cn("size-4.5 text-ink2 transition-transform", open && "rotate-180")} aria-hidden="true" />
      </button>
      {open ? (
        <ul id={listId} className="flex flex-col divide-y divide-line2 rounded-lg bg-card2 px-3">
          {current
            .filter((c) => c.kind === "expense" && c.archivedAt === null)
            .sort((a, b) => a.sortOrder - b.sortOrder)
            .map((c) => (
              <li key={c.id} className="flex flex-wrap items-center gap-x-3 gap-y-2 py-2.5">
                <span className="flex min-w-[9rem] flex-1 items-center gap-2.5">
                  <CategoryToken category={c} className="size-8" />
                  <span className="truncate text-body-sm">{c.name}</span>
                </span>
                <BucketChoice name={`bucket-${c.id}`} label={`${c.name}: bucket`} value={c.bucket} onChange={(b) => onChange(c.id, b)} />
              </li>
            ))}
        </ul>
      ) : (
        <ul id={listId} className="flex flex-col gap-1">
          {groups
            .filter((g) => g.items.length)
            .map((g) => (
              <li key={g.bucket ?? "none"} className="flex items-baseline gap-2 text-footnote">
                <span className="size-2 shrink-0 translate-y-[-0.1em] rounded-full" style={{ backgroundColor: BUCKET_COLORS[g.bucket ?? "unsorted"] }} aria-hidden="true" />
                <span className="text-ink">{g.bucket ? BUCKET_LABELS[g.bucket] : "Not sorted"}:</span>
                <span className="min-w-0 truncate text-ink2">{shortList(g.items.map((c) => c.name), 3)}</span>
              </li>
            ))}
        </ul>
      )}
      {missing.length ? (
        <label className="mt-1 flex cursor-pointer items-start gap-3 rounded-lg bg-card2 p-3">
          <input
            type="checkbox"
            checked={allAdded}
            onChange={(e) => onAddDefaults(e.target.checked ? missing.map((m) => m.id) : [])}
            className="mt-0.5 size-5 shrink-0 accent-[var(--t-link)]"
          />
          <span>
            <span className="block text-body-sm">Add {missing.map((m) => m.name).join(" and ")} categories</span>
            <span className="block text-footnote text-ink2">
              {missing.map((m) => `${m.name} counts as ${m.bucket === "savings" ? "savings" : "a need"}`).join("; ")}. SIPs and loan payments get a home.
            </span>
          </span>
        </label>
      ) : null}
    </section>
  );
}
