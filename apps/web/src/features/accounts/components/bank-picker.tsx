import { INSTITUTIONS, type InstitutionId, institutionById } from "@trace/shared/institutions";
import { ListPicker } from "@/components/ui/list-picker";
import type { PickerGroup } from "@/components/ui/list-picker-panel";
import { toInstitutionId } from "../utils/bank-fields";

const BY_NAME = [...INSTITUTIONS].sort((a, b) => a.name.localeCompare(b.name));
const NOT_LISTED = "None or other";
/** Option value for "None or other", so a form where nothing was chosen yet ticks no row. */
const NONE = "none";

/** Banks whose name, short name or hints contain every word typed. "None or other" always stays first. */
function bankGroups(query: string): PickerGroup[] {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  const matches = BY_NAME.filter((i) => {
    const text = [i.name, i.short, ...i.hints].join(" ").toLowerCase();
    return words.every((w) => text.includes(w));
  });
  return [
    { key: "none", options: [{ value: NONE, label: NOT_LISTED, content: <span className="text-body text-ink2">{NOT_LISTED}</span> }] },
    { key: "banks", label: "Banks and providers", options: matches.map((i) => ({ value: i.id, label: i.name, content: <span className="text-body">{i.name}</span> })) },
  ];
}

/**
 * The bank or provider behind an account: a searchable list of INSTITUTIONS by name, with "None or other" for
 * none. `picked` tells "None or other" (chosen) from "Choose bank" (not chosen yet).
 */
export function BankPicker({ id, labelId, value, picked, onChange, describedBy, invalid }: { id: string; labelId: string; value: InstitutionId | null; picked: boolean; onChange: (id: InstitutionId | null) => void; describedBy?: string; invalid?: boolean }) {
  const name = institutionById(value)?.name;
  const shown = name ?? (picked ? NOT_LISTED : "Choose bank");
  return (
    <ListPicker
      id={id}
      label="Bank"
      labelId={labelId}
      groups={bankGroups}
      value={value ?? (picked ? NONE : "")}
      onChange={(next) => onChange(toInstitutionId(next))}
      display={<span className={name ? "truncate" : "truncate text-ink3"}>{shown}</span>}
      searchable
      describedBy={describedBy}
      invalid={invalid}
    />
  );
}
