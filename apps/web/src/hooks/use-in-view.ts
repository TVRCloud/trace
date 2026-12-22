import { useCallback, useEffect, useState } from "react";

/**
 * Whether an element is on screen (IntersectionObserver, no scroll listener). Returns a callback ref and the flag.
 * `rootMargin` shrinks or grows the viewport edges ("-64px 0px 0px 0px" counts the top 64px as off screen).
 * It must use px or % on every side: rem and a missing unit throw.
 * True until measured, and always true where IntersectionObserver is missing or rejects the options (server, old browsers, tests).
 */
export function useInView<T extends Element>(rootMargin = "0px"): readonly [(node: T | null) => void, boolean] {
  const [node, setNode] = useState<T | null>(null);
  const [inView, setInView] = useState(true);
  const ref = useCallback((el: T | null) => setNode(el), []);
  useEffect(() => {
    if (!node || typeof IntersectionObserver === "undefined") return;
    let observer: IntersectionObserver;
    try {
      observer = new IntersectionObserver((entries) => {
        const last = entries[entries.length - 1];
        if (last) setInView(last.isIntersecting);
      }, { rootMargin });
    } catch {
      return;
    }
    observer.observe(node);
    return () => observer.disconnect();
  }, [node, rootMargin]);
  return [ref, inView] as const;
}
