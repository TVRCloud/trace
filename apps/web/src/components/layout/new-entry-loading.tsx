import { SkeletonCard } from "@/components/feedback/skeleton-card";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog";

/** The New entry frame while its code loads (first open on a slow line): the same dialog, the form's shape. */
export function NewEntryLoading({ onClose }: { onClose: () => void }) {
  return (
    <Dialog open onOpenChange={(open) => (open ? undefined : onClose())}>
      <DialogContent className="w-[min(100%-2rem,34rem)] rounded-xl sm:max-w-[34rem] max-sm:top-auto max-sm:bottom-0 max-sm:w-full max-sm:max-w-full max-sm:translate-y-0 max-sm:rounded-b-none max-sm:pb-[max(1rem,env(safe-area-inset-bottom))]">
        <DialogHeader>
          <DialogTitle className="text-title2">New entry</DialogTitle>
          <DialogDescription className="text-body-sm text-ink2">An expense, income or transfer.</DialogDescription>
        </DialogHeader>
        <SkeletonCard label="Loading the form" lines={5} className="ring-0" />
      </DialogContent>
    </Dialog>
  );
}
