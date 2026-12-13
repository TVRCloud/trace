import { Search } from "lucide-react";
import type { ComponentProps } from "react";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";
import { SEARCH_MAX } from "../utils/search-term";

/** A search box for a list: magnifier, pill shape, and a label for screen readers (placeholders aren't labels). */
export function AdminSearchInput({ label, className, ...props }: Omit<ComponentProps<typeof Input>, "type"> & { label: string }) {
  return (
    <div className={cn("relative min-w-0", className)}>
      <label htmlFor={props.id} className="sr-only">
        {label}
      </label>
      <Search className="pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2 text-ink3" aria-hidden="true" />
      <Input type="search" autoComplete="off" maxLength={SEARCH_MAX} className="h-11 rounded-full pl-10" {...props} />
    </div>
  );
}
