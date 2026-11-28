import { CircleAlert } from "lucide-react";

/** A whole-form error: icon plus text, never colour alone (design rule 5). */
export function FormAlert({ message }: { message?: string }) {
  if (!message) return null;
  return (
    <div role="alert" className="flex items-start gap-2.5 rounded-md bg-destructive/10 px-4 py-3 text-[15px] text-ink">
      <CircleAlert className="mt-0.5 size-[18px] shrink-0 text-destructive" aria-hidden="true" />
      <p>{message}</p>
    </div>
  );
}
