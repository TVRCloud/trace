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
    first?.focus();
  }, [form, attempt]);
}
