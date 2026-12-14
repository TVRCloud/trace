import { FilePen } from "lucide-react";
import { Card } from "@/components/layout/card";
import { Button } from "@/components/ui/button";
import { clearDraft, useHasDraft } from "@/lib/drafts";

/**
 * A draft kept from last time, shown on the page that owns the form (Android's
 * "Restore unsaved entry?"): Restore opens the form with what was typed,
 * Discard deletes it. Nothing shows when there is no draft or its form is open.
 */
export function UnsentDraftPrompt({ draftKey, what = "entry", open = false, onRestore }: { draftKey: string; what?: string; open?: boolean; onRestore: () => void }) {
  const has = useHasDraft(draftKey);
  if (!has || open) return null;
  return (
    <Card as="div" padding="list" role="status" className="flex flex-wrap items-center gap-x-3 gap-y-2 px-3">
      <FilePen className="size-4.5 shrink-0 text-ink2" aria-hidden="true" />
      <div className="min-w-0 flex-1">
        <p className="text-subhead">Unsent draft</p>
        <p className="text-footnote text-ink2">Restore unsaved {what}?</p>
      </div>
      <div className="flex gap-2">
        <Button size="sm" variant="ghost" onClick={() => clearDraft(draftKey)}>
          Discard
        </Button>
        <Button size="sm" onClick={onRestore}>
          Restore
        </Button>
      </div>
    </Card>
  );
}
