import type { Category } from "@trace/shared/categories";
import { Archive, Ellipsis, Pencil } from "lucide-react";
import { CategoryToken } from "@/components/brand/category-token";
import { Button } from "@/components/ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/components/ui/dropdown-menu";

/** One live category: token, name (opens it), and a menu to edit or archive. "Sending…" while an edit waits. */
export function CategoryRow({ category, sending = false, onEdit, onArchive }: { category: Category; sending?: boolean; onEdit: () => void; onArchive: () => void }) {
  return (
    <li className="flex items-center gap-3 rounded-lg px-3 py-2 hover:bg-card2">
      <CategoryToken category={category} className="size-10" />
      <button type="button" onClick={onEdit} className="min-w-0 flex-1 truncate text-left text-body outline-none focus-visible:underline">
        {category.name}
        {sending ? <span className="block text-footnote text-ink2">Sending…</span> : null}
      </button>
      <DropdownMenu>
        <DropdownMenuTrigger asChild>
          <Button variant="ghost" size="icon-sm" aria-label={`More for ${category.name}`} className="text-ink2">
            <Ellipsis />
          </Button>
        </DropdownMenuTrigger>
        <DropdownMenuContent align="end">
          <DropdownMenuItem onSelect={onEdit}>
            <Pencil /> Edit
          </DropdownMenuItem>
          <DropdownMenuItem onSelect={onArchive}>
            <Archive /> Archive
          </DropdownMenuItem>
        </DropdownMenuContent>
      </DropdownMenu>
    </li>
  );
}
