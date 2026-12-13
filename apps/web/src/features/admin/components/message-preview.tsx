import { Megaphone } from "lucide-react";
import { previewText } from "../utils/announcement";

/** How the message will look: as a phone notification and as a row in the inbox. Same words, so what you type is what they see. */
export function MessagePreview({ title, body }: { title: string; body: string }) {
  const text = previewText(title, body);
  return (
    <section aria-label="Preview" className="grid gap-3">
      <h2 className="text-headline">Preview</h2>
      <div className="grid gap-4 rounded-xl bg-card2 p-4">
        <div>
          <p className="pb-1.5 text-caption text-ink2">On their phone</p>
          <div className="grid gap-0.5 rounded-lg bg-card p-3 ring-1 ring-line2">
            <p className="flex items-center gap-1.5 text-caption text-ink2">
              <span className="grid size-4 place-items-center rounded-sm bg-primary text-primary-foreground" aria-hidden="true">
                <Megaphone className="size-2.5" />
              </span>
              Trace · now
            </p>
            <p className="line-clamp-1 text-body-sm font-semibold">{text.title}</p>
            <p className="line-clamp-3 text-footnote text-ink2">{text.body}</p>
          </div>
        </div>
        <div>
          <p className="pb-1.5 text-caption text-ink2">In their inbox</p>
          <div className="flex min-h-16 items-center gap-3 rounded-xl bg-card p-3 ring-1 ring-line2">
            <span className="grid size-10 shrink-0 place-items-center rounded-full bg-card2 text-ink2" aria-hidden="true">
              <Megaphone className="size-5" />
            </span>
            <span className="min-w-0 flex-1">
              <span className="block break-words text-body-sm font-semibold">{text.title}</span>
              <span className="block break-words text-footnote text-ink2">{text.body}</span>
              <span className="block text-caption text-ink2">just now</span>
            </span>
            <span className="size-2.5 shrink-0 rounded-full bg-hero" aria-hidden="true" />
          </div>
        </div>
      </div>
    </section>
  );
}
