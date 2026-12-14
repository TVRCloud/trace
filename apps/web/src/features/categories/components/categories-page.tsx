import { useQuery } from "@tanstack/react-query";
import { type CategoryKind, pickable } from "@trace/shared/categories";
import { Plus, RotateCcw, Shapes } from "lucide-react";
import { useState } from "react";
import { CategoryToken } from "@/components/brand/category-token";
import { EmptyState } from "@/components/feedback/empty-state";
import { PendingWrites } from "@/components/feedback/pending-writes";
import { QueryState } from "@/components/feedback/query-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { DetailDialog } from "@/components/layout/detail-dialog";
import { DetailPanel } from "@/components/layout/detail-panel";
import { UnsentDraftPrompt } from "@/components/feedback/unsent-draft-prompt";
import { PageHeader } from "@/components/layout/page-header";
import { Button } from "@/components/ui/button";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useCanWrite } from "@/hooks/use-can-write";
import { usePendingWrites } from "@/hooks/use-pending-writes";
import { useUnsavedGate } from "@/hooks/use-unsaved-gate";
import { useWide } from "@/hooks/use-wide";
import { useOutbox } from "@/lib/outbox";
import type { OutboxEntry } from "@/lib/outbox-queue";
import { categoriesQuery } from "@/lib/categories";
import { cn } from "@/lib/utils";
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
  const wide = useWide();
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
      {/* The list takes the full width; the opened category appears beside it (a dialog on a narrow window). The panel is a direct grid child so it can stick. */}
      <div className={cn("grid items-start gap-6", detail && wide ? "grid-cols-[minmax(0,1fr)_clamp(24rem,30vw,34rem)]" : "grid-cols-1")}>
        <div className="flex min-w-0 flex-col gap-4.5">
          <Tabs value={kind} onValueChange={(v) => setKind(v as CategoryKind)}>
            <TabsList aria-label="Kind">
              <TabsTrigger value="expense">Spending</TabsTrigger>
              <TabsTrigger value="income">Income</TabsTrigger>
            </TabsList>
          </Tabs>
          <PendingWrites entries={waiting} onFix={fix} />
          <QueryState query={query} what="load your categories" skeleton={<SkeletonRows count={8} label="Loading categories" className="rounded-lg bg-card p-2 ring-1 ring-line2" />}>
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
                  <ul className="grid grid-cols-[repeat(auto-fill,minmax(min(100%,16rem),1fr))] gap-1 rounded-lg bg-card p-2 ring-1 ring-line2">
                    {live.map((c) => (
                      <CategoryRow key={c.id} category={c} sending={pending.pendingIds.has(c.id)} onEdit={() => gate.ask(() => setDialog({ mode: "edit", category: c }))} onArchive={() => actions.archive(c)} />
                    ))}
                  </ul>
                )}
                {archived.length ? (
                  <section className="rounded-lg bg-card p-2 ring-1 ring-line2">
                    <h2 className="px-3 pt-2 pb-1 text-headline">Archived</h2>
                    <ul className="grid grid-cols-[repeat(auto-fill,minmax(min(100%,16rem),1fr))] gap-1">
                      {archived.map((c) => (
                        <li key={c.id} className="flex items-center gap-3 rounded-lg px-3 py-2 opacity-80">
                          <CategoryToken category={c} className="size-9" />
                          <span className="min-w-0 flex-1 truncate">{c.name}</span>
                          <Button variant="ghost" size="sm" disabled={!canWrite} title={reason} onClick={() => actions.restore(c)}>
                            <RotateCcw /> Restore
                          </Button>
                        </li>
                      ))}
                    </ul>
                  </section>
                ) : null}
              </>
            )}
          </QueryState>
        </div>
        {detail && wide ? (
          <DetailPanel title={detailTitle} description={DETAIL_TEXT} onClose={() => setDialog(null)} gate={gate} itemKey={detailKey}>
            {detail}
          </DetailPanel>
        ) : null}
      </div>
      {!wide ? (
        <DetailDialog open={detail !== null} title={detailTitle} description={DETAIL_TEXT} onClose={() => setDialog(null)} gate={gate}>
          {detail}
        </DetailDialog>
      ) : null}
    </>
  );
}
