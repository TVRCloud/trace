import { useState } from "react";
import { Button } from "@/components/ui/button";
import { DeleteAccountDialog } from "./delete-account-dialog";

/** The danger zone at the bottom of Settings (issue #43): what deleting does, and the button that opens the confirmation. */
export function DeleteAccountSection() {
  const [open, setOpen] = useState(false);
  return (
    <section className="flex flex-col items-start gap-3 rounded-xl bg-card p-5 ring-1 ring-destructive/30" aria-labelledby="delete-account">
      <div>
        <h2 id="delete-account" className="text-headline text-destructive">
          Delete account
        </h2>
        <p className="text-footnote text-ink2">
          Permanently deletes your account and everything in it, right away. It can't be undone, and we can't bring it back.
        </p>
      </div>
      <Button variant="destructive" onClick={() => setOpen(true)}>
        Delete account…
      </Button>
      <DeleteAccountDialog open={open} onOpenChange={setOpen} />
    </section>
  );
}
