import { useQuery } from "@tanstack/react-query";
import { type CategoryKind, pickable } from "@trace/shared/categories";
import { Plus, RotateCcw, Shapes } from "lucide-react";
import { useState } from "react";
import { CategoryToken } from "@/components/brand/category-token";
import { EmptyState } from "@/components/feedback/empty-state";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Card } from "@/components/layout/card";
import { CardHeader } from "@/components/layout/card-header";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { ListRow } from "@/components/layout/list-row";
import { UnsentDraftPrompt } from "@/components/feedback/unsent-draft-prompt";
import { PageHeader } from "@/components/layout/page-header";
import { Toolbar } from "@/components/layout/toolbar";
import { Button } from "@/components/ui/button";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useCanWrite } from "@/hooks/use-can-write";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { useOutbox } from "@/lib/outbox";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { categoriesQuery } from "@/lib/categories";
import { useCategoryActions } from "../hooks/use-category-actions";
import type { CategoryValues } from "../utils/category-values";
import { type CategoryDialogState, CategoryForm, categoryTitle } from "./category-form";
import { CategoryRow } from "./category-row";

const DETAIL_TEXT = "A name, an icon, a colour and, for spending, its bucket.";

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
  // Saves waiting for the connection (issue #56): new ones on top, failed edits too so they can be fixed.
  const pending = usePendingWrites("category");
  const outbox = useOutbox();
  const waiting = [...pending.creates, ...outbox.filter((e) => e.kind === "category.update" && e.status === "failed")];
  const { canWrite, reason } = useCanWrite("archive or restore categories");
  const fix = (entry: OutboxEntry) =>
    gate.ask(() =>
      setDialog({
        mode: "fix",
        kind,
        category: entry.kind === "category.update" ? (all.find((c) => c.id === entry.entityId) ?? null) : null,
        draft: entry.draft as CategoryValues,
        outboxKey: entry.key,
        createId: entry.kind === "category.create" ? entry.entityId : null,
      }),
    );

  const detail = dialog ? <CategoryForm state={dialog} onClose={() => setDialog(null)} onDirtyChange={gate.setUnsaved} /> : null;
  const detailTitle = dialog ? categoryTitle(dialog) : "Category";
  const detailKey = dialog ? (dialog.mode === "edit" ? dialog.category.id : dialog.mode === "fix" ? dialog.outboxKey : `new:${dialog.kind}`) : undefined;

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
      <UnsentDraftPrompt draftKey={`category.new.${kind}`} what="category" open={!!dialog} onRestore={() => setDialog({ mode: "create", kind })} />
      {/* The list always takes the full width; the opened category shows in the detail sheet. */}
      <div className="flex min-w-0 flex-col gap-4.5">
        <Toolbar aria-label="Filter categories">
          <Tabs value={kind} onValueChange={(v) => setKind(v as CategoryKind)}>
            <TabsList aria-label="Kind">
              <TabsTrigger value="expense">Spending</TabsTrigger>
              <TabsTrigger value="income">Income</TabsTrigger>
            </TabsList>
          </Tabs>
        </Toolbar>
        <PendingWrites entries={waiting} onFix={fix} />
        <QueryState query={query} what="load your categories" skeleton={
            <Card padding="list">
              <SkeletonRows count={8} label="Loading categories" />
            </Card>
          }>
          {() => (
            <>
              {live.length === 0 ? (
                <EmptyState
                  icon={Shapes}
                  title={kind === "expense" ? "No spending categories" : "No income categories"}
                  body="Categories sort what you spend and receive. Add one with a name, an icon and a colour."
                  action={
                    <Button onClick={() => gate.ask(() => setDialog({ mode: "create", kind }))}>
                      <Plus /> Add category
                    </Button>
                  }
                />
              ) : (
                <Card padding="list">
                  <ul className="grid grid-cols-[repeat(auto-fill,minmax(min(100%,16rem),1fr))] gap-1">
                    {live.map((c) => (
                      <CategoryRow key={c.id} category={c} sending={pending.pendingIds.has(c.id)} selected={dialog?.mode === "edit" && dialog.category.id === c.id} onEdit={() => gate.ask(() => setDialog({ mode: "edit", category: c }))} onArchive={() => actions.archive(c)} />
                    ))}
                  </ul>
                </Card>
              )}
              {archived.length ? (
                <Card padding="list" aria-labelledby="categories-archived">
                  <div className="px-3 pt-2 pb-1">
                    <CardHeader id="categories-archived" title="Archived" count={archived.length} />
                  </div>
                  <ul className="grid grid-cols-[repeat(auto-fill,minmax(min(100%,16rem),1fr))] gap-1">
                    {archived.map((c) => (
                      <li key={c.id}>
                        <ListRow
                          as="static"
                          className="opacity-80"
                          leading={<CategoryToken category={c} className="size-10" />}
                          title={c.name}
                          trailing={
                            <Button variant="ghost" size="sm" disabled={!canWrite} title={reason} onClick={() => actions.restore(c)}>
                              <RotateCcw /> Restore
                            </Button>
                          }
                        />
                      </li>
                    ))}
                  </ul>
                </Card>
              ) : null}
            </>
          )}
        </QueryState>
      </div>
      <DetailDialog open={detail !== null} title={detailTitle} description={DETAIL_TEXT} onClose={() => setDialog(null)} gate={gate} itemKey={detailKey}>
        {detail}
      </DetailDialog>
    </>
  );
}
