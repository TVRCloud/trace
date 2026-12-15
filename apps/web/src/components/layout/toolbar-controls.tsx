import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

/**
 * The controls of a `Toolbar` (a segment, selects, pickers). On a narrow toolbar (under 56rem, `@4xl`) they take one
 * row of their own that scrolls sideways (snapping, the next control peeking out, no scrollbar on touch); the focus
 * ring has room above and below. From 56rem they join the toolbar's own row. The controls are focusable, so keyboard
 * users reach every one and the row follows focus. Needs the `Toolbar` as its container.
 */
export function ToolbarControls({ className, ...props }: ComponentProps<"div">) {
  return (
    <div
      className={cn(
        "-mx-2 -my-1 flex basis-full snap-x snap-proximity items-center gap-2 overflow-x-auto overscroll-x-contain px-2 py-1 pointer-coarse:[scrollbar-width:none] pointer-coarse:[&::-webkit-scrollbar]:hidden [&>*]:shrink-0 [&>*]:snap-start @4xl:contents",
        className,
      )}
      {...props}
    />
  );
}
