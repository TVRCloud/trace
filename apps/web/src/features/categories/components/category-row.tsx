import type { Category } from "@trace/shared/categories";
import { Archive, Pencil } from "lucide-react";
import { CategoryToken } from "@/components/brand/category-token";
import { ActionMenu } from "@/components/ui/action-menu";

/** One live category: token, name (opens it), and a menu to edit or archive. "Sending…" while an edit waits. */
export function CategoryRow({ category, sending = false, onEdit, onArchive }: { category: Category; sending?: boolean; onEdit: () => void; onArchive: () => void }) {
  return (
    <li className="flex items-center gap-3 rounded-lg px-3 py-2 hover:bg-card2">
      <CategoryToken category={category} className="size-10" />
      <button type="button" onClick={onEdit} className="min-w-0 flex-1 truncate text-left text-body outline-none focus-visible:underline">
        {category.name}
        {sending ? <span className="block text-footnote text-ink2">Sending…</span> : null}
      </button>
      <ActionMenu
        label={`More for ${category.name}`}
        items={[
          { icon: Pencil, label: "Edit", onSelect: onEdit },
          { icon: Archive, label: "Archive", onSelect: onArchive },
        ]}
      />
    </li>
  );
}
