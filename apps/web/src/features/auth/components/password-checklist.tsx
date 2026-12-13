import { passwordChecks } from "@trace/shared/schemas/auth";
import { Check } from "lucide-react";
import { cn } from "@/lib/utils";

/**
 * The password rules, visible before submitting and ticked live as you type (same rules as the app and server).
 * Without an email (password reset: the page doesn't know it) the "not your email" line is left out.
 */
export function PasswordChecklist({ id, password, email }: { id: string; password: string; email?: string }) {
  return (
    <ul id={id} aria-label="Password requirements" className="grid gap-2 rounded-md bg-card2/60 px-4 py-3">
      {passwordChecks(password, email ?? "").filter((check) => email !== undefined || check.id !== "notEmail").map((check) => (
        <li key={check.id} className={cn("flex items-center gap-2.5 text-footnote", check.met ? "text-ink" : "text-ink2")}>
          <span
            aria-hidden="true"
            className={cn(
              "grid size-4.5 place-items-center rounded-full border-[1.5px] transition-colors",
              check.met ? "border-income bg-income text-primary-foreground" : "border-line",
            )}
          >
            {check.met ? <Check className="size-3 stroke-[3]" /> : null}
          </span>
          {check.label}
          <span className="sr-only">{check.met ? "(done)" : "(not yet)"}</span>
        </li>
      ))}
    </ul>
  );
}
