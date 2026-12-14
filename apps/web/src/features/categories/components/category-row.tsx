import type { Category } from "@trace/shared/categories";
import { Archive, Pencil } from "lucide-react";
import { CategoryToken } from "@/components/brand/category-token";
import { ListRow } from "@/components/layout/list-row";
import { ActionMenu } from "@/components/ui/action-menu";

/** One live category as a `ListRow`: token, name (opens it), and a menu to edit or archive. "Sending…" while an edit waits. The open one is `selected`. */
export function CategoryRow({
  category,
  sending = false,
  selected = false,
  onEdit,
  onArchive,
}: {
  category: Category;
  sending?: boolean;
  selected?: boolean;
  onEdit: () => void;
  onArchive: () => void;
}) {
  return (
    <li>
      <ListRow
        leading={<CategoryToken category={category} className="size-10" />}
        title={category.name}
        subtitle={sending ? "Sending…" : undefined}
        selected={selected}
        onClick={onEdit}
        trailing={
          <ActionMenu
            label={`More for ${category.name}`}
            items={[
              { icon: Pencil, label: "Edit", onSelect: onEdit },
              { icon: Archive, label: "Archive", onSelect: onArchive },
            ]}
          />
        }
      />
    </li>
  );
}
