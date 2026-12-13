import { useId } from "react";
import { cn } from "@/lib/utils";
import { type Audience, peopleText } from "../utils/announcement";

function Choice({ value, current, onChange, label, hint, name }: { value: Audience; current: Audience; onChange: (v: Audience) => void; label: string; hint: string; name: string }) {
  return (
    <label
      className={cn(
        "flex min-h-14 cursor-pointer items-start gap-3 rounded-md bg-card2 p-3 ring-1 ring-transparent has-focus-visible:ring-3 has-focus-visible:ring-ring/40",
        value === current && "ring-ink",
      )}
    >
      <input type="radio" name={name} value={value} checked={value === current} onChange={() => onChange(value)} className="mt-1 size-4 shrink-0 accent-primary" />
      <span className="min-w-0">
        <span className="block text-body-sm font-semibold">{label}</span>
        <span className="block text-footnote text-ink2">{hint}</span>
      </span>
    </label>
  );
}

/** Everyone, or chosen people. "Everyone" says how many people that is right now, or why it can't. */
export function AudienceChoice({ value, onChange, everyone, everyoneFailed }: { value: Audience; onChange: (v: Audience) => void; everyone: number | null; everyoneFailed: boolean }) {
  const name = useId();
  const everyoneHint = everyone !== null ? peopleText(everyone) : everyoneFailed ? "Couldn't count the people" : "Counting people";
  return (
    <fieldset className="grid gap-2">
      <legend className="mb-1 text-subhead">Who gets it</legend>
      <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
        <Choice name={name} value="all" current={value} onChange={onChange} label="Everyone" hint={everyoneHint} />
        <Choice name={name} value="users" current={value} onChange={onChange} label="Chosen people" hint="Pick them by name or email" />
      </div>
    </fieldset>
  );
}
