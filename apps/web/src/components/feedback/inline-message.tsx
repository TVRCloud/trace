import { CircleAlert, Info } from "lucide-react";
import { cn } from "@/lib/utils";

/** A calm message in the page flow (the app's InlineMessage): icon plus text; `warn` uses the warm warning surface, not alarm red. */
export function InlineMessage({ message, warn = false, className }: { message?: string; warn?: boolean; className?: string }) {
  if (!message) return null;
  const Icon = warn ? CircleAlert : Info;
  return (
    <div
      role={warn ? "alert" : "status"}
      className={cn("flex items-start gap-3 rounded-md p-3.5 text-body-sm", warn ? "bg-warning text-on-warning" : "bg-card2 text-ink", className)}
    >
      <Icon className="mt-0.5 size-5 shrink-0" aria-hidden="true" />
      <p>{message}</p>
    </div>
  );
}
