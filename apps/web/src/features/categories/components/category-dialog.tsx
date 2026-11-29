import { ACCOUNT_SWATCHES, type AccountColor } from "@trace/shared/accounts";
import { CATEGORY_ICONS, CATEGORY_NAME_MAX, type Category, type CategoryIcon, type CategoryKind, createCategorySchema, updateCategorySchema } from "@trace/shared/categories";
import { newId } from "@trace/shared/id";
import { Check } from "lucide-react";
import { useRef, useState } from "react";
import { CATEGORY_ICON_COMPONENTS, CategoryToken } from "@/components/brand/category-token";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Field, FieldError, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { Spinner } from "@/components/ui/spinner";
import { cn } from "@/lib/utils";
import { useCategoryActions } from "../hooks/use-category-actions";

export type CategoryDialogState = { mode: "create"; kind: CategoryKind } | { mode: "edit"; category: Category } | null;

/** Add or edit a category: live token preview, name, icon grid, colour dots. */
export function CategoryDialog({ state, onClose }: { state: CategoryDialogState; onClose: () => void }) {
  return (
    <Dialog open={!!state} onOpenChange={(open) => (open ? null : onClose())}>
      {state ? <Body key={state.mode === "edit" ? state.category.id : state.kind} state={state} onClose={onClose} /> : null}
    </Dialog>
  );
}

function Body({ state, onClose }: { state: NonNullable<CategoryDialogState>; onClose: () => void }) {
  const editing = state.mode === "edit" ? state.category : null;
  const [name, setName] = useState(editing?.name ?? "");
  const [icon, setIcon] = useState<CategoryIcon>(editing?.icon ?? "tag");
  const [color, setColor] = useState<AccountColor>(editing?.color ?? "blue");
  const [error, setError] = useState<string>();
  const [formError, setFormError] = useState<string>();
  const id = useRef(newId());
  const { create, update } = useCategoryActions();
  const pending = create.isPending || update.isPending;

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setFormError(undefined);
    const parsed = editing
      ? updateCategorySchema.safeParse({ name, icon, color })
      : createCategorySchema.safeParse({ id: id.current, kind: state.mode === "create" ? state.kind : "expense", name, icon, color });
    if (!parsed.success) return setError(parsed.error.issues[0]?.message);
    try {
      if (editing) await update.mutateAsync({ id: editing.id, input: { name, icon, color } });
      else await create.mutateAsync(parsed.data as Parameters<typeof create.mutateAsync>[0]);
      onClose();
    } catch (err) {
      setFormError(err instanceof Error ? err.message : "Couldn't save. Try again.");
    }
  }

  return (
    <DialogContent className="gap-0 p-0 sm:max-w-md">
      <form onSubmit={submit} noValidate>
        <DialogHeader className="px-6 pt-6">
          <DialogTitle className="text-title3">{editing ? `Edit ${editing.name}` : "New category"}</DialogTitle>
          <DialogDescription className="text-body-sm text-ink2">A name, an icon and a colour.</DialogDescription>
        </DialogHeader>
        <div className="flex flex-col gap-5 px-6 py-5">
          <div className="flex items-center gap-3">
            <CategoryToken category={{ icon, color }} className="size-14" />
            <p className="font-display text-title3">{name || "Category"}</p>
          </div>
          <InlineMessage warn message={formError} />
          <Field data-invalid={!!error}>
            <FieldLabel htmlFor="category-name" className="text-subhead text-ink">
              Name
            </FieldLabel>
            <Input id="category-name" value={name} maxLength={CATEGORY_NAME_MAX} autoFocus aria-invalid={!!error} onChange={(e) => { setName(e.target.value); setError(undefined); }} />
            {error ? <FieldError>{error}</FieldError> : null}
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
                    onClick={() => setIcon(key)}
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
                  onClick={() => setColor(c)}
                  className="grid size-9 place-items-center rounded-full text-white outline-none focus-visible:ring-3 focus-visible:ring-ring/40"
                  style={{ backgroundColor: `var(--t-row-${c})` }}
                >
                  {color === c ? <Check className="size-4" strokeWidth={3} aria-hidden="true" /> : null}
                </button>
              ))}
            </div>
          </fieldset>
        </div>
        <DialogFooter className="mx-0 mb-0 rounded-b-xl px-6">
          <Button type="button" variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button type="submit" disabled={pending}>
            {pending ? <Spinner /> : null} {editing ? "Save changes" : "Add category"}
          </Button>
        </DialogFooter>
      </form>
    </DialogContent>
  );
}
