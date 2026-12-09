import { useQuery } from "@tanstack/react-query";
import { type Category, type CategoryKind, pickable } from "@trace/shared/categories";
import { Archive, Ellipsis, Pencil, Plus, RotateCcw, Shapes } from "lucide-react";
import { useState } from "react";
import { CategoryToken } from "@/components/brand/category-token";
import { InlineMessage } from "@/components/feedback/inline-message";
import { MasterDetail } from "@/components/layout/master-detail";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/components/ui/dropdown-menu";
import { Skeleton } from "@/components/ui/skeleton";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { categoriesQuery } from "@/lib/categories";
import { useCategoryActions } from "../hooks/use-category-actions";
import { type CategoryDialogState, CategoryForm, categoryTitle } from "./category-form";

/** Manage categories: expense and income lists, add, edit, archive with Undo, archived ones to restore. */
export function CategoriesPage() {
  const query = useQuery(categoriesQuery);
  const [kind, setKind] = useState<CategoryKind>("expense");
  const [dialog, setDialog] = useState<CategoryDialogState>(null);
  const actions = useCategoryActions();
  const gate = useUnsavedGate(!!dialog);
  const all = query.data ?? [];
  const live = pickable(all, kind);
  const archived = all.filter((c) => c.kind === kind && c.archivedAt !== null);

  return (
    <>
      <PageHeader
        title="Categories"
        subtitle="What you spend on and where money comes from."
        actions={
          <Button onClick={() => gate.ask(() => setDialog({ mode: "create", kind }))}>
            <Plus /> <span className="max-sm:sr-only">Add category</span>
          </Button>
        }
      />
      <MasterDetail
        title={dialog ? categoryTitle(dialog) : "Category"}
        description="A name, an icon and a colour."
        detail={dialog ? <CategoryForm state={dialog} onClose={() => setDialog(null)} onDirtyChange={gate.setUnsaved} /> : null}
        onClose={() => setDialog(null)}
        gate={gate}
        emptyIcon={Shapes}
        emptyTitle="Pick a category"
        emptyBody="Open one to rename it, change its icon or colour, or add a new one."
      >
      <div className="flex max-w-3xl flex-col gap-4">
        <Tabs value={kind} onValueChange={(v) => setKind(v as CategoryKind)}>
          <TabsList aria-label="Kind">
            <TabsTrigger value="expense">Spending</TabsTrigger>
            <TabsTrigger value="income">Income</TabsTrigger>
          </TabsList>
        </Tabs>
        {query.isPending ? (
          <Skeleton className="h-96 rounded-xl" />
        ) : query.isError ? (
          <div className="flex flex-col items-start gap-3">
            <InlineMessage warn message="Your categories didn't load. Check your connection and try again." />
            <Button variant="secondary" onClick={() => void query.refetch()}>
              Try again
            </Button>
          </div>
        ) : (
          <>
            <ul className="grid grid-cols-1 gap-1 rounded-xl bg-card p-2 ring-1 ring-line2 sm:grid-cols-2">
              {live.map((c) => (
                <Row key={c.id} category={c} onEdit={() => gate.ask(() => setDialog({ mode: "edit", category: c }))} onArchive={() => actions.archive(c)} />
              ))}
            </ul>
            {archived.length ? (
              <section className="rounded-xl bg-card p-2 ring-1 ring-line2">
                <h2 className="px-3 pt-2 pb-1 text-headline">Archived</h2>
                <ul className="grid grid-cols-1 gap-1 sm:grid-cols-2">
                  {archived.map((c) => (
                    <li key={c.id} className="flex items-center gap-3 rounded-lg px-3 py-2 opacity-80">
                      <CategoryToken category={c} className="size-9" />
                      <span className="min-w-0 flex-1 truncate">{c.name}</span>
                      <Button variant="ghost" size="sm" onClick={() => actions.restore(c)}>
                        <RotateCcw /> Restore
                      </Button>
                    </li>
                  ))}
                </ul>
              </section>
            ) : null}
          </>
        )}
      </div>
      </MasterDetail>
    </>
  );
}

function Row({ category, onEdit, onArchive }: { category: Category; onEdit: () => void; onArchive: () => void }) {
  return (
    <li className="flex items-center gap-3 rounded-lg px-3 py-2 hover:bg-card2">
      <CategoryToken category={category} className="size-10" />
      <button type="button" onClick={onEdit} className="min-w-0 flex-1 truncate text-left text-body outline-none focus-visible:underline">
        {category.name}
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
