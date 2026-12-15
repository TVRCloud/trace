import { cn } from "@/lib/utils";
import { SidebarMenu } from "@/components/ui/sidebar";
import { type NavGroup, type NavItem, isNavActive } from "./nav-items";
import { SidebarRow } from "./sidebar-row";

/**
 * The break before a group, the same height in both states so the icons below never move: a muted sentence-case
 * label near its items (2.25rem tall, label at the foot) or plain 1rem of space for a group without one, and on the
 * rail a hairline centred in that same height. Nothing before the first group.
 */
export function GroupBreak({ label, first }: { label?: string; first?: boolean }) {
  if (first) return null;
  return (
    <div className={cn("relative flex items-end", label ? "h-9 pb-1.5" : "h-4")} aria-hidden="true">
      {label ? <p className="px-3 text-footnote whitespace-nowrap text-ink3 transition-opacity duration-200 ease-settle group-data-[collapsible=icon]:opacity-0 motion-reduce:transition-none">{label}</p> : null}
      <hr className="absolute inset-x-2 top-1/2 border-line2 opacity-0 transition-opacity duration-200 ease-settle group-data-[collapsible=icon]:opacity-100 motion-reduce:transition-none" />
    </div>
  );
}

export function SidebarGroupSection({ group, first, items, pathname, reviewCount, onRailHover }: { group: NavGroup; first: boolean; items: readonly NavItem[]; pathname: string; reviewCount: number; onRailHover?: () => void }) {
  return (
    <section aria-label={group.label}>
      <GroupBreak label={group.hideLabel ? undefined : group.label} first={first} />
      <SidebarMenu className="gap-0.5">
        {group.items.map((item) => (
          <SidebarRow key={item.to} item={item} active={isNavActive(pathname, item, items)} count={item.badge === "review" ? reviewCount : undefined} onRailHover={onRailHover} />
        ))}
      </SidebarMenu>
    </section>
  );
}
