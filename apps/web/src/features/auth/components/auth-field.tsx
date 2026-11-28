import type { LucideIcon } from "lucide-react";
import type { ComponentProps, ReactNode } from "react";
import { Field, FieldDescription, FieldError, FieldLabel } from "@/components/ui/field";
import { InputGroup, InputGroupAddon, InputGroupInput } from "@/components/ui/input-group";

/**
 * Label above, then one input group: a leading icon, the input, and an
 * optional trailing control (show password). Error or hint underneath,
 * linked for screen readers.
 */
export function AuthField({
  id,
  label,
  icon: Icon,
  error,
  hint,
  trailing,
  ...input
}: ComponentProps<"input"> & { id: string; label: string; icon: LucideIcon; error?: string; hint?: ReactNode; trailing?: ReactNode }) {
  const describedBy = error ? `${id}-error` : hint ? `${id}-hint` : undefined;
  return (
    <Field data-invalid={!!error}>
      <FieldLabel htmlFor={id} className="text-subhead text-ink">
        {label}
      </FieldLabel>
      <InputGroup>
        <InputGroupInput id={id} aria-invalid={!!error} aria-describedby={describedBy} {...input} />
        <InputGroupAddon align="inline-start">
          <Icon aria-hidden="true" />
        </InputGroupAddon>
        {trailing ? <InputGroupAddon align="inline-end">{trailing}</InputGroupAddon> : null}
      </InputGroup>
      {error ? (
        <FieldError id={`${id}-error`}>{error}</FieldError>
      ) : hint ? (
        <FieldDescription id={`${id}-hint`}>{hint}</FieldDescription>
      ) : null}
    </Field>
  );
}
