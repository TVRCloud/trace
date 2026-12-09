import type { LucideIcon } from "lucide-react";
import type { ReactNode } from "react";
import { useMediaQuery } from "@/hooks/use-media-query";
import { DetailDialog } from "./detail-dialog";
import { DetailPanel } from "./detail-panel";

/** From this width a list has room for a panel beside it (the sidebar takes about 16 rem of it). */
export const WIDE = "(min-width: 80rem)";

/** Whether the window is wide enough to show the opened item in a panel instead of a dialog. */
export const useWide = () => useMediaQuery(WIDE);

/**
 * A list with the opened item beside it. On a wide window the item shows in a panel on the right (with a short hint
 * while nothing is open); on a narrower one it opens in a dialog, a bottom sheet on a phone. `detail` is the opened
 * item's content, or null when nothing is open; the same content is used both ways.
 */
export function MasterDetail({
  children,
  detail,
  title,
  description,
  onClose,
  unsaved,
  emptyIcon: EmptyIcon,
  emptyTitle,
  emptyBody,
}: {
  children: ReactNode;
  detail: ReactNode | null;
  title: string;
  description?: string;
  onClose: () => void;
  unsaved?: boolean;
  emptyIcon: LucideIcon;
  emptyTitle: string;
  emptyBody: string;
}) {
  const wide = useWide();
  if (!wide) {
    return (
      <>
        {children}
        <DetailDialog open={detail !== null} title={title} description={description} onClose={onClose} unsaved={unsaved}>
          {detail}
        </DetailDialog>
      </>
    );
  }
  return (
    <div className="grid grid-cols-[minmax(0,1fr)_clamp(24rem,30vw,34rem)] items-start gap-6">
      <div className="min-w-0">{children}</div>
      {detail !== null ? (
        <DetailPanel title={title} description={description} onClose={onClose} unsaved={unsaved}>
          {detail}
        </DetailPanel>
      ) : (
        <aside aria-label={title} className="sticky top-6 flex flex-col items-center gap-2 rounded-xl bg-card px-6 py-14 text-center ring-1 ring-line2">
          <span className="mb-1 grid size-14 place-items-center rounded-full bg-card2 text-link" aria-hidden="true">
            <EmptyIcon className="size-6" />
          </span>
          <h2 className="text-title3">{emptyTitle}</h2>
          <p className="max-w-[34ch] text-body-sm text-ink2">{emptyBody}</p>
        </aside>
      )}
    </div>
  );
}
