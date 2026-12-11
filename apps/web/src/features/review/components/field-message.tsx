import { CircleAlert } from "lucide-react";

/** A field's own error under it, with an icon so colour is not the only signal (states.md); nothing when there is none. */
export function FieldMessage({ id, message }: { id: string; message?: string }) {
  if (!message) return null;
  return (
    <p id={id} role="alert" className="flex items-start gap-1.5 text-footnote text-expense">
      <CircleAlert className="mt-0.5 size-4 shrink-0" aria-hidden="true" />
      {message}
    </p>
  );
}
