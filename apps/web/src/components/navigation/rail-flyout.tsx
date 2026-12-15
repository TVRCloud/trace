import { Link } from "@tanstack/react-router";
import type { ReactNode } from "react";
import { Popover, PopoverAnchor, PopoverContent } from "@/components/ui/popover";
import { cn } from "@/lib/utils";
import { type NavItem, isNavActive } from "./nav-items";
import type { FlyoutController } from "./use-flyout-controller";

/**
 * A rail group with sub-pages: its icon (the child, the popover's anchor) and the flyout of pages beside it. An
 * anchor, not a trigger, so a click on an icon that hover opened can't close it. No tooltip on the icon: the flyout
 * names the group. Short enter animation, none on exit (a replaced flyout never fades beside its successor).
 */
export function RailFlyout({ id, label, items, pathname, controller, children }: { id: string; label: string; items: readonly NavItem[]; pathname: string; controller: FlyoutController; children: ReactNode }) {
  return (
    <Popover open={controller.openId === id} onOpenChange={(open) => controller.setOpen(id, open)}>
      <PopoverAnchor asChild>{children}</PopoverAnchor>
      <PopoverContent
        side="right"
        align="start"
        sideOffset={12}
        className="w-[min(14rem,calc(100vw-2rem))] p-1.5 duration-150"
        onMouseEnter={controller.keep}
        onMouseLeave={controller.leave}
        // A press on a rail icon is not an outside click: Radix would close the flyout and the click reopen it (a blink).
        onInteractOutside={(event) => {
          if ((event.target as HTMLElement | null)?.closest?.("[data-flyout-anchor]")) event.preventDefault();
        }}
        onOpenAutoFocus={(event) => {
          if (controller.viaHover.current) event.preventDefault();
        }}
        onCloseAutoFocus={(event) => event.preventDefault()}
      >
        <nav aria-label={label} className="flex flex-col gap-0.5">
          <p className="px-2.5 pt-1 pb-1 text-footnote text-ink3">{label}</p>
          {items.map((item) => {
            const active = isNavActive(pathname, item, items);
            return (
              <Link
                key={item.to}
                to={item.to}
                aria-current={active ? "page" : undefined}
                onClick={controller.closeNow}
                className={cn(
                  "flex h-9 items-center gap-2 rounded-md px-2.5 text-body-sm text-ink outline-hidden hover:bg-accent focus-visible:bg-accent focus-visible:ring-3 focus-visible:ring-ring/40 [&_svg]:size-[1.125rem] [&_svg]:text-ink2",
                  active && "bg-accent font-semibold",
                )}
              >
                <item.icon aria-hidden="true" /> {item.label}
              </Link>
            );
          })}
        </nav>
      </PopoverContent>
    </Popover>
  );
}
