import { type Category, type CategoryKind } from "@trace/shared/categories";
import { createCategorySchema, updateCategorySchema } from "@trace/shared/categories-schemas";
import { newId } from "@trace/shared/id";
import { useRef, useState } from "react";
import { toast } from "sonner";
import { ApiError, conflictCurrent } from "@/lib/api-error";
import { QUEUED_MESSAGE, enqueue, removeEntry } from "@/lib/outbox";
import type { OutboxKind } from "@/lib/outbox-queue";
import { type CategoryValues, categoryInput } from "../utils/category-values";
import { useCategoryActions } from "./use-category-actions";

type Last = { kind: OutboxKind; entityId: string; input: unknown; base?: number };

/**
 * Saving one category (issue #56): one id for the form's life, the edit's base
 * version (409 when it changed elsewhere), and "Save when connection is back".
 * `save` returns the name error to show, or null when it saved or failed as a whole (`error`).
 */
export function useCategorySave({ editing, kind, outboxKey, createId, onSaved }: { editing: Category | null; kind: CategoryKind; outboxKey?: string; createId?: string; onSaved: () => void }) {
  const { create, update } = useCategoryActions();
  const id = useRef(createId ?? newId());
  const last = useRef<Last | null>(null);
  const [error, setError] = useState<unknown>(null);
  const [base, setBase] = useState<number | undefined>(editing?.updatedAt);

  async function save(values: CategoryValues, baseOverride?: number): Promise<string | null> {
    setError(null);
    const input = categoryInput(values, kind);
    const parsed = editing ? updateCategorySchema.safeParse(input) : createCategorySchema.safeParse({ id: id.current, kind, ...input });
    if (!parsed.success) return parsed.error.issues[0]?.message ?? "Enter a name";
    try {
      if (editing) {
        last.current = { kind: "category.update", entityId: editing.id, input, base: baseOverride ?? base };
        await update.mutateAsync({ id: editing.id, input, base: baseOverride ?? base });
      } else {
        last.current = { kind: "category.create", entityId: id.current, input: parsed.data };
        await create.mutateAsync(parsed.data as Parameters<typeof create.mutateAsync>[0]);
        id.current = newId();
      }
      if (outboxKey) removeEntry(outboxKey);
      onSaved();
      return null;
    } catch (err) {
      if (err instanceof ApiError && err.issues.length) return err.issues[0]?.message ?? null;
      setError(err);
      return null;
    }
  }

  function queue(label: string, draft: CategoryValues) {
    if (!last.current) return;
    enqueue({ ...last.current, label, draft });
    if (last.current.kind === "category.create") id.current = newId();
    toast(QUEUED_MESSAGE);
    setError(null);
    onSaved();
  }

  return {
    save,
    queue,
    error,
    clearError: () => setError(null),
    latest: conflictCurrent<Category>(error),
    rebase: (updatedAt: number | undefined) => setBase(updatedAt),
    pending: create.isPending || update.isPending,
  };
}
