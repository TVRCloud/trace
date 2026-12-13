import { Check, Copy } from "lucide-react";
import { useState } from "react";
import { shortReference } from "../utils/transaction-view";

/** The transaction's short reference with a copy button; the whole id is copied, so support can find the row. */
export function ReferenceCopy({ id }: { id: string }) {
  const [copied, setCopied] = useState(false);
  async function copy() {
    try {
      await navigator.clipboard.writeText(id);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      // Clipboard blocked (permissions, insecure context): the reference stays selectable.
    }
  }
  return (
    <span className="-my-1.5 flex items-center gap-1">
      <span className="tabular select-all text-ink">{shortReference(id)}</span>
      <button
        type="button"
        onClick={() => void copy()}
        className="grid size-8 place-items-center rounded-full text-ink2 transition-colors hover:bg-card2 hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40 focus-visible:outline-none"
        aria-label={copied ? "Reference copied" : "Copy reference"}
      >
        {copied ? <Check className="size-4" aria-hidden="true" /> : <Copy className="size-4" aria-hidden="true" />}
      </button>
      <span className="sr-only" role="status">
        {copied ? "Reference copied" : ""}
      </span>
    </span>
  );
}
