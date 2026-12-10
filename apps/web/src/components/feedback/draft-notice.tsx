import { History } from "lucide-react";
import { Button } from "@/components/ui/button";

/** The form opened with a draft kept from last time (issue #56): say so, and offer a clean start. */
export function DraftNotice({ onStartOver }: { onStartOver: () => void }) {
  return (
    <div role="status" className="flex flex-wrap items-center gap-x-3 gap-y-2 rounded-md bg-card2 p-3 text-body-sm text-ink">
      <History className="size-4.5 shrink-0 text-ink2" aria-hidden="true" />
      <p className="min-w-0 flex-1">Restored what you were typing.</p>
      <Button type="button" size="sm" variant="ghost" onClick={onStartOver}>
        Start over
      </Button>
    </div>
  );
}
