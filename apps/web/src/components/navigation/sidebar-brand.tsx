import { Link } from "@tanstack/react-router";
import { PanelLeftClose, PanelLeftOpen } from "lucide-react";
import { BrandMark } from "@/components/brand/brand-mark";
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip";
import { useSidebar } from "@/components/ui/sidebar";
import { RowIcon } from "./sidebar-row";

const FOCUS = "outline-none focus-visible:ring-3 focus-visible:ring-ring/40";

/**
 * The top row, the one place the sidebar toggles from (⌘B does the same). Expanded: the Trace mark and name link home,
 * with the Collapse button at the end. On the rail the mark sits in the same slot and turns into the Expand icon on
 * hover or focus; pressing it opens the panel. Not a toggle in the phone sheet, where it only links home.
 */
export function SidebarBrand() {
  const { state, toggleSidebar, isMobile } = useSidebar();
  const rail = !isMobile && state === "collapsed";
  return (
    <div className="flex h-10 items-center">
      {rail ? (
        <Tooltip>
          <TooltipTrigger asChild>
            <button
              type="button"
              onClick={toggleSidebar}
              aria-label="Expand sidebar"
              aria-expanded={false}
              aria-keyshortcuts="Meta+B Control+B"
              className={`group/brand grid size-9 shrink-0 place-items-center rounded-full text-ink2 hover:bg-card2/70 hover:text-ink ${FOCUS}`}
            >
              <span className="relative grid size-9 place-items-center">
                <BrandMark className="size-8 transition-opacity duration-150 group-hover/brand:opacity-0 group-focus-visible/brand:opacity-0 motion-reduce:transition-none" />
                <PanelLeftOpen className="absolute size-[1.125rem] opacity-0 transition-opacity duration-150 group-hover/brand:opacity-100 group-focus-visible/brand:opacity-100 motion-reduce:transition-none" strokeWidth={1.9} aria-hidden="true" />
              </span>
            </button>
          </TooltipTrigger>
          <TooltipContent side="right">Expand (⌘B)</TooltipContent>
        </Tooltip>
      ) : (
        <>
          <Link to="/overview" aria-label="Trace home" className={`flex h-10 min-w-0 flex-1 items-center rounded-full ${FOCUS}`}>
            <RowIcon>
              <BrandMark className="size-8" />
            </RowIcon>
            <span className="pl-1.5 font-display text-title2 whitespace-nowrap text-ink">Trace</span>
          </Link>
          {isMobile ? null : (
            <Tooltip>
              <TooltipTrigger asChild>
                <button
                  type="button"
                  onClick={toggleSidebar}
                  aria-label="Collapse sidebar"
                  aria-expanded
                  aria-keyshortcuts="Meta+B Control+B"
                  className={`grid size-9 shrink-0 place-items-center rounded-full text-ink3 transition-colors hover:bg-card2/70 hover:text-ink active:bg-card2 ${FOCUS} [&_svg]:size-[1.125rem]`}
                >
                  <PanelLeftClose strokeWidth={1.9} aria-hidden="true" />
                </button>
              </TooltipTrigger>
              <TooltipContent side="right">Collapse (⌘B)</TooltipContent>
            </Tooltip>
          )}
        </>
      )}
    </div>
  );
}
