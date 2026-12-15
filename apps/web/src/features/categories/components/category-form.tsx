import { ACCOUNT_SWATCHES } from "@trace/shared/accounts";
import { CATEGORY_ICONS, CATEGORY_NAME_MAX, type Category, type CategoryKind } from "@trace/shared/categories";
import { Check } from "lucide-react";
import { useRef, useState } from "react";
import { CATEGORY_ICON_COMPONENTS, CategoryToken } from "@/components/brand/category-token";
import { BucketChoice } from "@/components/money-plan/bucket-choice";
import { DraftNotice } from "@/components/feedback/draft-notice";
import { PendingHint } from "@/components/feedback/pending-hint";
import { SaveProblem } from "@/components/feedback/save-problem";
import { Button } from "@/components/ui/button";
import { Field, FieldError, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { useFocusFirstError } from "@/hooks/use-focus-first-error";
import { useFormDraft } from "@/hooks/use-form-draft";
import { useReportDirty } from "@/hooks/use-report-dirty";
import { readDraft } from "@/lib/drafts";
import { cn } from "@/lib/utils";
import { useCategorySave } from "../hooks/use-category-save";
import { type CategoryValues, categoryValuesFrom } from "../utils/category-values";

export type CategoryDialogState =
  | { mode: "create"; kind: CategoryKind }
  | { mode: "edit"; category: Category }
  /** A queued save that failed, reopened with what was typed (issue #56). */
  | { mode: "fix"; kind: CategoryKind; category: Category | null; draft: CategoryValues; outboxKey: string; createId: string | null }
  | null;

/** The title of the add or edit view for this state. */
export const categoryTitle = (state: NonNullable<CategoryDialogState>) => (state.mode === "edit" ? `Edit ${state.category.name}` : state.mode === "fix" ? "Fix and save" : "New category");

/** Add or edit a category: live token preview, name, icon grid, colour dots. Shown in a side panel or a dialog by its page. */
export function CategoryForm({ state, onClose, onDirtyChange }: { state: NonNullable<CategoryDialogState>; onClose: () => void; onDirtyChange?: (dirty: boolean) => void }) {
  const key = state.mode === "edit" ? state.category.id : state.mode === "fix" ? state.outboxKey : state.kind;
  return <Body key={key} state={state} onClose={onClose} onDirtyChange={onDirtyChange} />;
}

function Body({ state, onClose, onDirtyChange }: { state: NonNullable<CategoryDialogState>; onClose: () => void; onDirtyChange?: (dirty: boolean) => void }) {
  const editing = state.mode === "edit" ? state.category : state.mode === "fix" ? state.category : null;
  const fix = state.mode === "fix" ? state : null;
  const draftKey = `category.${editing?.id ?? fix?.outboxKey ?? `new.${state.mode === "edit" ? "" : state.kind}`}`;
  const [baseline, setBaseline] = useState<CategoryValues>(() => categoryValuesFrom(editing));
  const [restored, setRestored] = useState(() => (fix ? null : readDraft<CategoryValues>(draftKey)));
  const [values, setValues] = useState<CategoryValues>(() => fix?.draft ?? restored ?? baseline);
  const [error, setError] = useState<string>();
  const [attempt, setAttempt] = useState(0);
  const formRef = useRef<HTMLFormElement>(null);
  useFocusFirstError(formRef, attempt);
  const kind = state.mode === "edit" ? state.category.kind : state.kind;
  const cat = useCategorySave({ editing, kind, outboxKey: fix?.outboxKey, createId: fix?.createId ?? undefined, onSaved: onClose });
  const dirty = JSON.stringify(values) !== JSON.stringify(baseline);
  const { discardDraft } = useFormDraft(draftKey, values, dirty);
  useReportDirty(dirty, onDirtyChange);
  const { name, icon, color, bucket } = values;
  const set = (next: Partial<CategoryValues>) => setValues((v) => ({ ...v, ...next }));

  async function submit(e?: React.FormEvent, base?: number) {
    e?.preventDefault();
    if (cat.pending) return;
    const found = await cat.save(values, base);
    if (found) {
      setError(found);
      setAttempt((n) => n + 1);
    }
  }

  const latest = cat.latest;
  return (
    <form ref={formRef} onSubmit={submit} noValidate className="flex flex-col gap-5">
      {restored ? (
        <DraftNotice
          onStartOver={() => {
            discardDraft();
            setRestored(null);
            setValues(baseline);
            setError(undefined);
          }}
        />
      ) : null}
      <div className="flex items-center gap-3">
        <CategoryToken category={{ icon, color }} className="size-14" />
        <p className="font-display text-title3">{name || "Category"}</p>
      </div>
      <Field data-invalid={!!error}>
        <FieldLabel htmlFor="category-name" className="text-subhead text-ink">
          Name
        </FieldLabel>
        <Input
          id="category-name"
          value={name}
          maxLength={CATEGORY_NAME_MAX}
          autoFocus
          aria-invalid={!!error}
          aria-describedby={error ? "category-name-error" : undefined}
          onChange={(e) => {
            set({ name: e.target.value });
            setError(undefined);
          }}
        />
        {error ? <FieldError id="category-name-error">{error}</FieldError> : null}
      </Field>
      <fieldset>
        <legend className="mb-2 text-subhead">Icon</legend>
        <div role="radiogroup" aria-label="Icon" className="grid grid-cols-[repeat(auto-fill,minmax(2.75rem,1fr))] gap-2">
          {CATEGORY_ICONS.map((key) => {
            const Icon = CATEGORY_ICON_COMPONENTS[key];
            return (
              <button
                key={key}
                type="button"
                role="radio"
                aria-checked={icon === key}
                aria-label={key}
                onClick={() => set({ icon: key })}
                className={cn("grid size-11 place-items-center rounded-full outline-none focus-visible:ring-3 focus-visible:ring-ring/40", icon === key ? "bg-primary text-primary-foreground" : "bg-card2 text-ink2 hover:text-ink")}
              >
                <Icon className="size-5" />
              </button>
            );
          })}
        </div>
      </fieldset>
      <fieldset>
        <legend className="mb-2 text-subhead">Colour</legend>
        <div role="radiogroup" aria-label="Colour" className="flex flex-wrap gap-3">
          {ACCOUNT_SWATCHES.map((c) => (
            <button
              key={c}
              type="button"
              role="radio"
              aria-checked={color === c}
              aria-label={c}
              onClick={() => set({ color: c })}
              className="grid size-9 place-items-center rounded-full text-white pointer-coarse:size-11 outline-none focus-visible:ring-3 focus-visible:ring-ring/40"
              style={{ backgroundColor: `var(--t-row-${c})` }}
            >
              {color === c ? <Check className="size-4" strokeWidth={3} aria-hidden="true" /> : null}
            </button>
          ))}
        </div>
      </fieldset>
      {kind === "expense" ? (
        <fieldset>
          <legend className="mb-1 text-subhead">Bucket</legend>
          <p className="mb-2 text-footnote text-ink2">
            Where it counts in your plan's split. Not sorted still counts as spent.
          </p>
          <BucketChoice name="category-bucket" label="Bucket" value={bucket ?? null} onChange={(b) => set({ bucket: b })} />
        </fieldset>
      ) : null}
      <SaveProblem
        error={cat.error}
        action="save the category"
        onQueue={() => cat.queue(name || "Category", values)}
        onRetry={() => void submit()}
        latest={latest ? <p>Now called {latest.name}. Use it, or save yours over it.</p> : undefined}
        onUseLatest={() => {
          if (!latest) return onClose();
          const next = categoryValuesFrom(latest);
          setBaseline(next);
          setValues(next);
          cat.rebase(latest.updatedAt);
          cat.clearError();
        }}
        onKeepMine={() => {
          if (latest) cat.rebase(latest.updatedAt);
          void submit(undefined, latest?.updatedAt);
        }}
      />
      <Button type="submit" size="lg" disabled={cat.pending}>
        {cat.pending ? <Spinner /> : null} {editing ? "Save changes" : "Add category"}
      </Button>
      <PendingHint pending={cat.pending} />
    </form>
  );
}
