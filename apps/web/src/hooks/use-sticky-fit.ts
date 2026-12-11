import { type RefObject, useLayoutEffect } from "react";
import { stickyFitTop } from "@/utils/sticky-fit";

/**
 * Keeps a sticky, scrolling panel's bottom inside the window (design.md, Layout: scroll model). Writes the panel's
 * current top to `--panel-top` so its `max-height` can be `100dvh - var(--panel-top) - gap`: before the page scrolls
 * far enough for the panel to stick, it is shorter, so the end of its content is never below the window. Updates once
 * per frame on scroll and resize, and when the page above it changes height (a banner, wrapping filters).
 */
export function useStickyFit(ref: RefObject<HTMLElement | null>) {
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const stickyTop = Number.parseFloat(getComputedStyle(el).top) || 0;
    let frame = 0;
    let last = Number.NaN;
    const update = () => {
      frame = 0;
      const top = stickyFitTop(el.getBoundingClientRect().top, stickyTop, window.innerHeight);
      if (top === last) return;
      last = top;
      el.style.setProperty("--panel-top", `${top}px`);
    };
    const schedule = () => {
      if (!frame) frame = requestAnimationFrame(update);
    };
    update();
    window.addEventListener("scroll", schedule, { passive: true });
    window.addEventListener("resize", schedule, { passive: true });
    const observer = new ResizeObserver(schedule);
    observer.observe(document.body);
    return () => {
      if (frame) cancelAnimationFrame(frame);
      window.removeEventListener("scroll", schedule);
      window.removeEventListener("resize", schedule);
      observer.disconnect();
    };
  }, [ref]);
}
