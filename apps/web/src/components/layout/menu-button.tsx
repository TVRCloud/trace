import { Menu } from "lucide-react";
import { HEADER_BUTTON } from "@/components/layout/header-button";
import { useSidebar } from "@/components/ui/sidebar";
import { cn } from "@/lib/utils";

/** The phone's way into the sidebar sheet (everything the bottom bar doesn't carry); not shown from 48rem, where the sidebar is on screen. */
export function MenuButton({ className }: { className?: string }) {
  const { setOpenMobile } = useSidebar();
  return (
    <button type="button" onClick={() => setOpenMobile(true)} aria-label="Open menu" className={cn(HEADER_BUTTON, "md:hidden", className)}>
      <Menu className="size-5" strokeWidth={1.9} aria-hidden="true" />
    </button>
  );
}
