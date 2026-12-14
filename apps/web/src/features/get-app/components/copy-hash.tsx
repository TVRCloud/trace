import { Check, Copy } from "lucide-react";
import { useState } from "react";
import { Button } from "@/components/ui/button";

/** The APK's SHA-256 with a copy button, for people who check a download before installing it. */
export function CopyHash({ sha256 }: { sha256: string }) {
  const [copied, setCopied] = useState(false);
  async function copy() {
    try {
      await navigator.clipboard.writeText(sha256);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      // Clipboard blocked: the hash stays selectable.
    }
  }
  return (
    <div className="rounded-md bg-card2 p-3.5">
      <p id="sha-label" className="text-footnote text-ink2">
        SHA-256 checksum, to check the file is untouched
      </p>
      <div className="mt-1.5 flex items-start gap-2">
        <code aria-labelledby="sha-label" className="min-w-0 flex-1 select-all break-all font-mono text-footnote text-ink">
          {sha256}
        </code>
        <Button type="button" size="sm" variant="secondary" onClick={() => void copy()} aria-label={copied ? "Checksum copied" : "Copy checksum"}>
          {copied ? <Check aria-hidden="true" /> : <Copy aria-hidden="true" />}
          {copied ? "Copied" : "Copy"}
        </Button>
      </div>
    </div>
  );
}
