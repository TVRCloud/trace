import type { ComponentProps, ReactNode } from "react";
import { Field, FieldDescription, FieldError, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";

/** Label above, input, then the error or a hint, linked for screen readers. `prefix` sits inside the field (₹). */
export function FormField({
  id,
  label,
  error,
  hint,
  prefix,
  className,
  ...input
}: ComponentProps<"input"> & { id: string; label: string; error?: string; hint?: ReactNode; prefix?: string }) {
  const describedBy = error ? `${id}-error` : hint ? `${id}-hint` : undefined;
  return (
    <Field data-invalid={!!error} className={className}>
      <FieldLabel htmlFor={id} className="text-subhead text-ink">
        {label}
      </FieldLabel>
      <div className="relative">
        {prefix ? (
          <span className="pointer-events-none absolute inset-y-0 left-4 grid place-items-center text-body text-ink2" aria-hidden="true">
            {prefix}
          </span>
        ) : null}
        <Input id={id} aria-invalid={!!error} aria-describedby={describedBy} className={cn(prefix && "pl-9")} {...input} />
      </div>
      {error ? (
        <FieldError id={`${id}-error`}>{error}</FieldError>
      ) : hint ? (
        <FieldDescription id={`${id}-hint`} className="text-footnote text-ink2">
          {hint}
        </FieldDescription>
      ) : null}
    </Field>
  );
}
