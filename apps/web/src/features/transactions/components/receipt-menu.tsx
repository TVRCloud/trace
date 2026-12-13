import type { Transaction } from "@trace/shared/transactions";
import { Copy, Pencil, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { ActionMenu } from "@/components/ui/action-menu";
import { useCanWrite } from "@/hooks/use-can-write";
import { shortReference } from "../utils/transaction-view";

/**
 * The receipt's ••• menu: the full edit form, the reference (copies the whole id, so support can find the row), when
 * it was last changed, and Delete. A delete is never queued (states.md section 4): offline it says why it waits.
 */
export function ReceiptMenu({ transaction: t, changed, onEdit, onDelete }: { transaction: Transaction; changed: string | null; onEdit: () => void; onDelete: () => void }) {
  const { canWrite, reason } = useCanWrite("delete it");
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
    <ActionMenu
      label="More actions"
      variant="secondary"
      className="rounded-full"
      triggerProps={{ "data-receipt-edit": true }}
      items={[
        { icon: Pencil, label: "Edit all details", onSelect: onEdit },
        {
          icon: Copy,
          label: (
            <>
              Copy reference <span className="tabular text-ink2">{shortReference(t.id)}</span>
            </>
          ),
          onSelect: () => void copyReference(),
        },
        ...(changed ? [{ note: `Changed ${changed}` }] : []),
        { icon: Trash2, label: "Delete", destructive: true, disabled: !canWrite, reason, onSelect: onDelete },
      ]}
    />
  );
}
