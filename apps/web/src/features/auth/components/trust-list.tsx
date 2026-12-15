import { Landmark, MessageSquareLock, MonitorSmartphone } from "lucide-react";

const POINTS = [
  { icon: MessageSquareLock, text: "Your messages stay on your phone. Only the transaction is kept." },
  { icon: Landmark, text: "Trace never asks for your bank login." },
  { icon: MonitorSmartphone, text: "One account for the web and your phone." },
];

/** Why it's safe, in three short rows (same as the app's sign-in screen). */
export function TrustList() {
  return (
    <section aria-label="Private by design" className="mt-8">
      <p className="mb-2 px-1 text-footnote text-ink3">Private by design</p>
      <ul className="divide-y divide-line rounded-row bg-card ring-1 ring-line2">
        {POINTS.map((p) => (
          <li key={p.text} className="flex items-center gap-3.5 px-4 py-3 text-body-sm">
            <span className="grid size-6.5 shrink-0 place-items-center rounded-full bg-hero/14 text-link" aria-hidden="true">
              <p.icon className="size-3.5" />
            </span>
            {p.text}
          </li>
        ))}
      </ul>
    </section>
  );
}
