import { Link } from "@tanstack/react-router";
import type { ReactNode } from "react";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuLabel, DropdownMenuTrigger } from "@/components/ui/dropdown-menu";
import { type NavItem, isNavActive } from "./nav-items";

/** The rail's Admin menu: the admin pages in a flyout beside the icon. Loaded on the first press (Radix dropdown), like the account menu. */
export function AdminFlyout({ trigger, items, pathname }: { trigger: ReactNode; items: readonly NavItem[]; pathname: string }) {
  return (
    <DropdownMenu defaultOpen>
      <DropdownMenuTrigger asChild>{trigger}</DropdownMenuTrigger>
      <DropdownMenuContent side="right" align="start" sideOffset={12} className="w-[min(14rem,calc(100vw-2rem))] rounded-lg p-1.5">
        <DropdownMenuLabel className="text-caption text-ink3">Admin</DropdownMenuLabel>
        {items.map((item) => {
          const active = isNavActive(pathname, item, items);
          return (
            <DropdownMenuItem key={item.to} asChild className={active ? "bg-accent font-semibold" : undefined}>
              <Link to={item.to} aria-current={active ? "page" : undefined}>
                <item.icon /> {item.label}
              </Link>
            </DropdownMenuItem>
          );
        })}
      </DropdownMenuContent>
    </DropdownMenu>
  );
}
