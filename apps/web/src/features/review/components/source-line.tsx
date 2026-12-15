import type { Capture } from "@trace/shared/captures";
import { MessageSquareText, Smartphone } from "lucide-react";

/** Where a captured payment came from: SMS or a bank app notification, with the bank and account digits. */
export function SourceLine({ capture }: { capture: Capture | null }) {
  if (!capture) return null;
  const Icon = capture.channel === "sms" ? MessageSquareText : Smartphone;
  return (
    <span className="inline-flex items-center gap-1 text-footnote text-ink2">
      <Icon className="size-3.5" aria-hidden="true" />
      {capture.channel === "sms" ? "SMS" : "Notification"}
      {capture.bankName ? ` · ${capture.bankName}` : ""}
      {capture.last4 ? ` ••${capture.last4}` : ""}
    </span>
  );
}
