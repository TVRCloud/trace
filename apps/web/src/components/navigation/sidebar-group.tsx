import { SidebarMenu } from "@/components/ui/sidebar";
import { type NavGroup, type NavItem, isNavActive } from "./nav-items";
import { SidebarRow } from "./sidebar-row";

/**
 * The break before a group. Expanded: a muted sentence-case label set close to its items (1.25rem above, 0.375rem
 * below), or plain space for a group without one. Rail: a hairline. Nothing before the first group.
 */
export function GroupBreak({ label, first }: { label?: string; first?: boolean }) {
  if (first) return null;
  return (
    <>
      {label ? <p className="px-3 pt-5 pb-1.5 text-caption text-ink3 group-data-[collapsible=icon]:hidden">{label}</p> : <div className="h-3 group-data-[collapsible=icon]:hidden" aria-hidden="true" />}
      <hr className="mx-2 my-2 hidden border-line2 group-data-[collapsible=icon]:block" aria-hidden="true" />
    </>
  );
}

export function SidebarGroupSection({ group, first, items, pathname, reviewCount }: { group: NavGroup; first: boolean; items: readonly NavItem[]; pathname: string; reviewCount: number }) {
  return (
    <section aria-label={group.label}>
      <GroupBreak label={group.hideLabel ? undefined : group.label} first={first} />
      <SidebarMenu className="gap-0.5">
        {group.items.map((item) => (
          <SidebarRow key={item.to} item={item} active={isNavActive(pathname, item, items)} count={item.badge === "review" ? reviewCount : undefined} />
        ))}
      </SidebarMenu>
    </section>
  );
}
