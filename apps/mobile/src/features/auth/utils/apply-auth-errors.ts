import { authFormErrors } from "@trace/shared";
import type { FieldValues, Path, UseFormReturn } from "react-hook-form";

/**
 * Puts an API error on the form: field messages next to their fields (the
 * first gets focus), and returns the whole-form message, if any.
 */
export function applyAuthErrors<T extends FieldValues>(
  form: UseFormReturn<T>,
  error: unknown,
  fields: readonly Path<T>[],
): string | undefined {
  const errors = authFormErrors(error, fields);
  for (const [name, message] of Object.entries(errors.fields)) {
    form.setError(name as Path<T>, { message: message as string }, { shouldFocus: true });
  }
  return errors.form;
}
