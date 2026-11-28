import { Plus } from "lucide-react";

/** New entry (placeholder until transactions arrive): opened from the sidebar or the round button. */
export function NewEntryPanel() {
  return (
    <div className="flex flex-col items-center gap-2 rounded-lg bg-card2 px-6 py-8 text-center">
      <span className="grid size-12 place-items-center rounded-full bg-card text-link" aria-hidden="true">
        <Plus className="size-6" />
      </span>
      <p className="text-headline">Coming next</p>
      <p className="max-w-[36ch] text-body-sm text-ink2">Add an expense, income or transfer in a few taps.</p>
    </div>
  );
}
