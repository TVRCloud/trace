import { Button } from "@/components/ui/button";
import { cn } from "@/lib/utils";

/** "Your edits will be lost": the question shown when something with unsaved edits is closed. */
export function DiscardNotice({ onKeep, onDiscard, className }: { onKeep: () => void; onDiscard: () => void; className?: string }) {
  return (
    <div role="alert" className={cn("mb-4 flex flex-col gap-2 rounded-lg bg-card2 p-3", className)}>
      <p className="text-body-sm text-ink2">Your edits will be lost.</p>
      <div className="flex gap-2">
        <Button type="button" variant="secondary" size="sm" className="flex-1" onClick={onKeep}>
          Keep editing
        </Button>
        <Button type="button" variant="destructive" size="sm" className="flex-1" onClick={onDiscard}>
          Discard
        </Button>
      </div>
    </div>
  );
}
