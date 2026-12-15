import { Check, Copy } from "lucide-react";
import { useState } from "react";
import { cn } from "@/lib/utils";

/**
 * "Reference 8f3a2c1d" in small secondary text with a copy button (states.md
 * section 3), so support can find the log line or the report.
 */
export function ErrorReference({ reference, className }: { reference: string; className?: string }) {
  const [copied, setCopied] = useState(false);
  async function copy() {
    try {
      await navigator.clipboard.writeText(reference);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      // Clipboard blocked (permissions, insecure context): the text stays selectable.
    }
  }
  return (
    <p className={cn("flex items-center justify-center gap-1 text-footnote text-ink2", className)}>
      Reference <span className="select-all font-mono text-ink">{reference}</span>
      <button
        type="button"
        onClick={() => void copy()}
        className="grid size-8 place-items-center pointer-coarse:size-11 rounded-full text-ink2 transition-colors hover:bg-card2 hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40 focus-visible:outline-none"
        aria-label={copied ? "Reference copied" : "Copy reference"}
      >
        {copied ? <Check className="size-4" aria-hidden="true" /> : <Copy className="size-4" aria-hidden="true" />}
      </button>
    </p>
  );
}
