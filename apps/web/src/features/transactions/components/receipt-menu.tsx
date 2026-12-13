import type { Transaction } from "@trace/shared/transactions";
import { Copy, Ellipsis, Pencil, Trash2 } from "lucide-react";
import { useId } from "react";
import { toast } from "sonner";
import { Button } from "@/components/ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuLabel, DropdownMenuSeparator, DropdownMenuTrigger } from "@/components/ui/dropdown-menu";
import { useCanWrite } from "@/hooks/use-can-write";
import { shortReference } from "../utils/transaction-view";

/**
 * The receipt's ••• menu: the full edit form, the reference (copies the whole id, so support can find the row), when
 * it was last changed, and Delete. A delete is never queued (states.md section 4): offline it says why it waits.
 */
export function ReceiptMenu({ transaction: t, changed, onEdit, onDelete }: { transaction: Transaction; changed: string | null; onEdit: () => void; onDelete: () => void }) {
  const { canWrite, reason } = useCanWrite("delete it");
  const reasonId = useId();
  async function copyReference() {
    try {
      await navigator.clipboard.writeText(t.id);
      toast("Reference copied");
    } catch {
      // Clipboard blocked (permissions, insecure context): show the reference so it can still be read out.
      toast.error(`Couldn't copy. The reference is ${shortReference(t.id)}.`);
    }
  }
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <Button type="button" variant="secondary" size="icon-sm" className="rounded-full" aria-label="More actions" data-receipt-edit>
          <Ellipsis />
        </Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end" className="w-64">
        <DropdownMenuItem onSelect={onEdit}>
          <Pencil /> Edit all details
        </DropdownMenuItem>
        <DropdownMenuItem onSelect={() => void copyReference()}>
          <Copy /> Copy reference <span className="tabular text-ink2">{shortReference(t.id)}</span>
        </DropdownMenuItem>
        {changed ? <DropdownMenuLabel className="font-normal text-ink2">Changed {changed}</DropdownMenuLabel> : null}
        <DropdownMenuSeparator />
        <DropdownMenuItem variant="destructive" disabled={!canWrite} aria-describedby={reason ? reasonId : undefined} onSelect={onDelete}>
          <Trash2 /> Delete
        </DropdownMenuItem>
        {reason ? <p id={reasonId} className="px-2 pb-1.5 text-caption text-ink2">{reason}</p> : null}
      </DropdownMenuContent>
    </DropdownMenu>
  );
}
