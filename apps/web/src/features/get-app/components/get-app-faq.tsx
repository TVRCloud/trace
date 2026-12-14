import { ChevronDown } from "lucide-react";
import type { ReactNode } from "react";
import { Link } from "@tanstack/react-router";
import { CONTACT_LABEL, CONTACT_URL } from "../utils/get-app-info";

function Item({ question, children }: { question: string; children: ReactNode }) {
  return (
    <details className="group rounded-xl bg-card ring-1 ring-line2">
      <summary className="flex cursor-pointer list-none items-center justify-between gap-3 rounded-xl p-4 text-headline text-ink outline-none focus-visible:ring-3 focus-visible:ring-ring/40 [&::-webkit-details-marker]:hidden">
        {question}
        <ChevronDown className="size-5 shrink-0 text-ink3 transition-transform group-open:rotate-180 motion-reduce:transition-none" aria-hidden="true" />
      </summary>
      <div className="space-y-3 px-4 pb-4 text-body text-ink2">{children}</div>
    </details>
  );
}

export function GetAppFaq() {
  return (
    <div className="grid gap-3">
      <Item question="Is it safe?">
        <p>
          Yes. Trace reads a bank message on your phone, keeps the original encrypted there, and sends only the amount, merchant and date. It never sells your data. Every detail is in the{" "}
          <Link to="/privacy" className="text-link hover:underline">
            privacy policy
          </Link>
          , and the checksum above lets you confirm the file is the one we published.
        </p>
      </Item>
      <Item question="Why isn't Trace on the Play Store yet?">
        <p>Apps that read SMS need a special approval from Google that takes time. Until then the app is shared as a file, and Android warns about any app installed that way.</p>
      </Item>
      <Item question="What does Trace ask permission for, and why?">
        <ul className="list-disc space-y-1.5 pl-5">
          <li><strong>Read SMS:</strong> to spot bank alerts like "Rs 250 debited" and log them.</li>
          <li><strong>Notification access:</strong> to read payment alerts from the bank and UPI apps you pick.</li>
          <li><strong>Install updates:</strong> so Trace can install a new version after you tap Check for updates.</li>
        </ul>
        <p>Each one is asked for on its own screen with a reason, and you can switch it off in Settings.</p>
      </Item>
      <Item question="How do I uninstall it?">
        <p>Press and hold the Trace icon, tap App info, then Uninstall. To remove your data too, delete your account first in Settings on the web or in the app.</p>
      </Item>
      <p className="px-1 text-footnote text-ink3">
        More questions? Ask on{" "}
        <a href={CONTACT_URL} className="text-link hover:underline" rel="noreferrer">
          {CONTACT_LABEL}
        </a>
        .
      </p>
    </div>
  );
}
