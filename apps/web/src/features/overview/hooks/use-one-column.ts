import { useLayoutEffect, useState } from "react";

/** The page container width from which Home's panels sit side by side (`@3xl`, 48rem). */
const TWO_COLUMNS_REM = 48;

/**
 * Whether Home's panel container is a single column, measured (not the window: the sidebar takes room). Lets the DOM
 * order follow what is seen, so the keyboard order is right on a phone and on a wide window. Attach `ref` to the container.
 */
export function useOneColumn() {
  const [element, ref] = useState<HTMLElement | null>(null);
  const [oneColumn, setOneColumn] = useState(false);
  // Before paint, so a phone never sees the wide order first.
  useLayoutEffect(() => {
    if (!element) return;
    const measure = () => {
      const rem = Number.parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;
      setOneColumn(element.clientWidth > 0 && element.clientWidth < TWO_COLUMNS_REM * rem);
    };
    measure();
    if (typeof ResizeObserver === "undefined") return;
    const observer = new ResizeObserver(measure);
    observer.observe(element);
    return () => observer.disconnect();
  }, [element]);
  return { ref, oneColumn };
}
