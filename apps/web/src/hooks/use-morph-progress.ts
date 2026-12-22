import { type RefObject, useLayoutEffect } from "react";
import { morphProgress } from "@/utils/morph-progress";

/**
 * Drives Home's morphing header. `header` is a `position: sticky` element whose `top` is `calc(bar-top - var(--range))`;
 * `top` is the part that scrolls away (its height is the range, written to `--range`). While the page scrolls this writes
 * `--p` (0 to 1) on the header with one passive scroll listener throttled to a frame, so React never re-renders per
 * frame and the CSS does the interpolation. Measures again when either element resizes. Cleans up on unmount.
 */
export function useMorphProgress(header: RefObject<HTMLElement | null>, top: RefObject<HTMLElement | null>) {
  useLayoutEffect(() => {
    const el = header.current;
    const part = top.current;
    if (!el || !part) return;
    let distance = 0;
    let last = -1;
    let frame = 0;
    const write = () => {
      frame = 0;
      const p = Number(morphProgress(window.scrollY, distance).toFixed(3));
      if (p === last) return;
      last = p;
      el.style.setProperty("--p", String(p));
    };
    const measure = () => {
      el.style.setProperty("--range", `${part.offsetHeight}px`);
      // Where the header sits on the page at rest: its parent's offset plus anything before it in the parent.
      let before = 0;
      for (let s = el.previousElementSibling; s; s = s.previousElementSibling) before += (s as HTMLElement).offsetHeight || 0;
      const restTop = (el.parentElement?.getBoundingClientRect().top ?? 0) + window.scrollY + before;
      const stickTop = Number.parseFloat(getComputedStyle(el).top) || 0;
      distance = restTop - stickTop;
      write();
    };
    const onScroll = () => {
      if (!frame) frame = requestAnimationFrame(write);
    };
    measure();
    window.addEventListener("scroll", onScroll, { passive: true });
    const observer = typeof ResizeObserver === "undefined" ? null : new ResizeObserver(measure);
    observer?.observe(el);
    observer?.observe(part);
    return () => {
      window.removeEventListener("scroll", onScroll);
      observer?.disconnect();
      if (frame) cancelAnimationFrame(frame);
    };
  }, [header, top]);
}
