import { Fragment, type ReactNode } from "react";

/**
 * Holds a loading skeleton's space from the first paint (states.md section 2): the skeleton is always laid out, but
 * invisible and hidden from screen readers until `visible` turns true (after the 300 ms delay, `useDelayedLoading`).
 * The content then arrives into its final shape instead of pushing the rest of the page down. It adds no box of its
 * own (`display: contents`), so the skeleton keeps its place in a grid or flex parent. On reveal it remounts, so the
 * skeleton's own "Loading ..." status is announced once, then, and not before.
 */
export function Reserved({ visible, children }: { visible: boolean; children: ReactNode }) {
  return (
    <Fragment key={visible ? "shown" : "held"}>
      <div aria-hidden={visible ? undefined : true} className={visible ? "contents" : "invisible contents"}>
        {children}
      </div>
    </Fragment>
  );
}
