import { type MouseEventHandler, useCallback, useEffect, useRef, useState } from "react";

/** A short rest on a rail icon opens its flyout, so sweeping the pointer down the rail flashes none. */
export const FLYOUT_OPEN_DELAY_MS = 90;
/** Long enough to cross the gap between the icon and its flyout. */
export const FLYOUT_CLOSE_DELAY_MS = 160;

export type FlyoutController = {
  /** Id of the group whose flyout is open, or null. Only one flyout exists at a time. */
  openId: string | null;
  /** True while the open flyout came from hover: it must not take the keyboard focus. */
  viaHover: { readonly current: boolean };
  /** Handlers for the rail icon of a group with sub-pages. */
  anchorProps: (id: string) => { onMouseEnter: MouseEventHandler; onMouseLeave: MouseEventHandler; onClick: MouseEventHandler; "data-flyout-anchor": "" };
  /** Pointer is inside the open flyout: keep it. */
  keep: () => void;
  /** Pointer left the flyout. */
  leave: () => void;
  /** A plain rail link is hovered, or a page was chosen: close at once. */
  closeNow: () => void;
  /** Radix asks to open or close (Escape, outside click). */
  setOpen: (id: string, open: boolean) => void;
};

/**
 * Hover-intent for the rail's flyouts (design.md, Sidebar). From nothing a flyout opens after a short rest; with one
 * already open the next icon takes over at once. Leaving closes after a short delay. Click, Enter and Space open it
 * at once (touch, keyboard). The sidebar owns one controller, so two flyouts can never be on screen together.
 */
export function useFlyoutController(): FlyoutController {
  const [openId, setOpenId] = useState<string | null>(null);
  const openRef = useRef<string | null>(null);
  const openTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const closeTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const viaHover = useRef(false);

  const show = useCallback((id: string | null) => {
    openRef.current = id;
    setOpenId(id);
  }, []);
  const clearTimers = useCallback(() => {
    if (openTimer.current) clearTimeout(openTimer.current);
    if (closeTimer.current) clearTimeout(closeTimer.current);
    openTimer.current = null;
    closeTimer.current = null;
  }, []);
  useEffect(() => clearTimers, [clearTimers]);

  const keep = useCallback(() => {
    if (closeTimer.current) clearTimeout(closeTimer.current);
    closeTimer.current = null;
  }, []);
  const leave = useCallback(() => {
    clearTimers();
    closeTimer.current = setTimeout(() => show(null), FLYOUT_CLOSE_DELAY_MS);
  }, [clearTimers, show]);
  const closeNow = useCallback(() => {
    clearTimers();
    show(null);
  }, [clearTimers, show]);
  const setOpen = useCallback((id: string, open: boolean) => {
    if (!open && openRef.current === id) show(null);
  }, [show]);
  const anchorProps = useCallback(
    (id: string) => ({
      onMouseEnter: () => {
        clearTimers();
        viaHover.current = true;
        if (openRef.current !== null) show(id);
        else openTimer.current = setTimeout(() => show(id), FLYOUT_OPEN_DELAY_MS);
      },
      onMouseLeave: leave,
      onClick: () => {
        clearTimers();
        // A click on an icon that hover already opened keeps it open and keeps its focus where it was.
        if (openRef.current !== id) viaHover.current = false;
        show(id);
      },
      "data-flyout-anchor": "" as const,
    }),
    [clearTimers, leave, show],
  );

  return { openId, viaHover, anchorProps, keep, leave, closeNow, setOpen };
}
