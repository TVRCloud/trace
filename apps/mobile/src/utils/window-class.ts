import { breakpoints } from "@trace/ui-tokens";

export type WindowClass = "compact" | "medium" | "expanded";

/** Layout follows the window's width, never the kind of device (original window_class.dart). */
export function windowClassFor(width: number): WindowClass {
  return width >= breakpoints.expanded ? "expanded" : width >= breakpoints.medium ? "medium" : "compact";
}
