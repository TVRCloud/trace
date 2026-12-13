import { type RefObject, useEffect } from "react";

/**
 * After a failed submit, moves focus to the first field marked
 * aria-invalid="true" in the form (states.md section 9), so keyboard and
 * screen reader users land on what needs fixing. `attempt` changes on every
 * submit that found errors (a counter), so the same errors focus again.
 */
export function useFocusFirstError(form: RefObject<HTMLElement | null>, attempt: number) {
  useEffect(() => {
    if (!attempt) return;
    const first = form.current?.querySelector<HTMLElement>('[aria-invalid="true"]');
    // A radio group (a picker) can't take focus itself: its selected choice, or the first, does.
    const target = first?.getAttribute("role") === "radiogroup" ? (first.querySelector<HTMLElement>('[role="radio"][aria-checked="true"]') ?? first.querySelector<HTMLElement>('[role="radio"]')) : first;
    target?.focus();
  }, [form, attempt]);
}
