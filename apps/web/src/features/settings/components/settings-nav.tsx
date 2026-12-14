/** The sections, in the order the page shows them. */
const NAV: { id: string; label: string }[] = [
  { id: "you", label: "You" },
  { id: "money", label: "Money and plan" },
  { id: "region", label: "Currency and region" },
  { id: "notifications", label: "Notifications" },
  { id: "appearance", label: "Appearance" },
  { id: "bank-messages", label: "Bank messages" },
  { id: "about", label: "About and account" },
];

function jump(id: string) {
  const el = document.getElementById(id);
  el?.scrollIntoView({ block: "start", behavior: window.matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
  el?.focus({ preventScroll: true });
}

/** The section list: from 64rem it sits at the left and jumps to a section (the page scrolls; sections are on one page, ADR 0037). */
export function SettingsNav() {
  return (
    <nav aria-label="Settings sections" className="hidden lg:sticky lg:top-6 lg:block lg:self-start">
      <ul className="flex flex-col gap-0.5">
        {NAV.map((n) => (
          <li key={n.id}>
            <button type="button" onClick={() => jump(n.id)} className="flex min-h-11 w-full items-center rounded-full px-4 text-left text-subhead text-ink2 outline-none transition-colors hover:bg-card2 hover:text-ink focus-visible:ring-3 focus-visible:ring-ring/40">
              {n.label}
            </button>
          </li>
        ))}
      </ul>
    </nav>
  );
}
