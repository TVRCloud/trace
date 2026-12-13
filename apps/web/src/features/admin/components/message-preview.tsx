import { Megaphone, Moon } from "lucide-react";
import { Badge } from "@/components/ui/badge";
import { LOCK_SCREEN_LINE, previewText } from "../utils/announcement";

const clock = new Intl.DateTimeFormat("en-IN", { hour: "numeric", minute: "2-digit", hour12: false });

function AppDot() {
  return (
    <span className="grid size-5 shrink-0 place-items-center rounded-sm bg-primary text-primary-foreground" aria-hidden="true">
      <Megaphone className="size-3" />
    </span>
  );
}

/**
 * How the message arrives, with the same words you are typing: the phone's lock screen (which hides the text, so it
 * says only "Trace: New alert"), the notification when pulled down, and the row in the inbox. Sticks in view on wide windows.
 */
export function MessagePreview({ title, body, urgent }: { title: string; body: string; urgent: boolean }) {
  const text = previewText(title, body);
  return (
    <section aria-labelledby="preview-heading" className="grid gap-3 xl:sticky xl:top-6">
      <h2 id="preview-heading" className="text-headline">
        Preview
      </h2>
      <div className="mx-auto grid w-full max-w-sm gap-4 rounded-xl bg-card2 p-3 ring-1 ring-line">
        <div className="grid gap-3 rounded-lg bg-background p-4 ring-1 ring-line2">
          <p className="text-center text-caption text-ink2">Lock screen</p>
          <p className="tabular text-center text-title1" aria-hidden="true">
            {clock.format(Date.now())}
          </p>
          <div className="flex items-center gap-2.5 rounded-lg bg-card p-3 ring-1 ring-line2">
            <AppDot />
            <p className="min-w-0 truncate text-footnote">{LOCK_SCREEN_LINE}</p>
            <span className="ml-auto shrink-0 text-caption text-ink2">now</span>
          </div>
        </div>
        <div className="grid gap-2 rounded-lg bg-background p-4 ring-1 ring-line2">
          <p className="text-caption text-ink2">When they open it</p>
          <div className="grid gap-1 rounded-lg bg-card p-3 ring-1 ring-line2">
            <p className="flex items-center gap-2 text-caption text-ink2">
              <AppDot />
              Trace · now
              {urgent ? (
                <Badge variant="accent" className="ml-auto">
                  Urgent
                </Badge>
              ) : null}
            </p>
            <p className="line-clamp-2 break-words text-body-sm font-semibold">{text.title}</p>
            <p className="line-clamp-4 break-words text-footnote text-ink2">{text.body}</p>
          </div>
          {urgent ? (
            <p className="flex items-center gap-1.5 text-caption text-ink2">
              <Moon className="size-3.5" aria-hidden="true" /> Sent even during quiet hours.
            </p>
          ) : null}
        </div>
        <div className="grid gap-2 rounded-lg bg-background p-4 ring-1 ring-line2">
          <p className="text-caption text-ink2">In their inbox</p>
          <div className="flex min-h-16 items-center gap-3 rounded-lg bg-card p-3 ring-1 ring-line2">
            <span className="min-w-0 flex-1">
              <span className="block break-words text-body-sm font-semibold">{text.title}</span>
              <span className="line-clamp-2 block break-words text-footnote text-ink2">{text.body}</span>
            </span>
            <span className="size-2.5 shrink-0 rounded-full bg-hero" role="img" aria-label="Unread" />
          </div>
        </div>
      </div>
    </section>
  );
}
