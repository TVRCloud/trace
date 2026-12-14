import { Check, Clock, Inbox } from "lucide-react";
import { Badge } from "@/components/ui/badge";
import type { Tone } from "../utils/delivery";

const ICON = { ok: Check, wait: Clock, quiet: Inbox } as const;
const VARIANT = { ok: "neutral", wait: "accent", quiet: "outline" } as const;

/** A status in words with a small icon; the tone only picks the look, so the colour is never the signal. */
export function StatusPill({ label, tone }: { label: string; tone: Tone }) {
  const Icon = ICON[tone];
  return (
    <Badge variant={VARIANT[tone]} className="whitespace-normal">
      <Icon aria-hidden="true" />
      {label}
    </Badge>
  );
}
