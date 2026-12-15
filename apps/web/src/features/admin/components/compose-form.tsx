import { useId } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Field, FieldError, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import { Switch } from "@/components/ui/switch";
import { Textarea } from "@/components/ui/textarea";
import { useOnline } from "@/hooks/use-online";
import type { useComposeForm } from "../hooks/use-compose-form";
import { ANNOUNCEMENT_LINKS, BODY_MAX, TITLE_MAX, countText } from "../utils/announcement";
import { AudienceChoice } from "./audience-choice";
import { PeopleCombobox } from "./people-combobox";

/**
 * The message form in three parts: who gets it, what it says, when it goes. Errors show once a field is left or Send is
 * pressed, never while typing. The Send button lives beside the summary and submits this form by its id.
 */
export function ComposeForm({ form, onSend }: { form: ReturnType<typeof useComposeForm>; onSend: () => void }) {
  const online = useOnline();
  const urgentId = useId();
  const titleError = form.shown("title");
  const bodyError = form.shown("body");
  const peopleError = form.shown("people");
  return (
    <form
      id="compose-form"
      className="grid gap-7"
      noValidate
      aria-label="New message"
      onSubmit={(e) => {
        e.preventDefault();
        onSend();
      }}
    >
      <section aria-labelledby="part-who" className="grid gap-3">
        <h3 id="part-who" className="text-headline">
          Who gets it
        </h3>
        <AudienceChoice value={form.audience} onChange={form.setAudience} everyone={form.everyone} everyoneFailed={form.audienceQuery.isError} />
        {form.audience === "users" ? (
          <Field>
            <FieldLabel htmlFor="message-people" className="text-subhead text-ink">
              People
            </FieldLabel>
            <PeopleCombobox
              id="message-people"
              people={form.people}
              onToggle={form.togglePerson}
              onRemove={form.removePerson}
              onRemoveLast={form.removeLastPerson}
              onClear={form.clearPeople}
              error={peopleError}
              onBlur={() => form.touch("people")}
            />
          </Field>
        ) : peopleError ? (
          <div id="audience-error" tabIndex={-1}>
            <FieldError>{peopleError}</FieldError>
          </div>
        ) : null}
      </section>
      <section aria-labelledby="part-what" className="grid gap-4">
        <h3 id="part-what" className="text-headline">
          What it says
        </h3>
        <Field>
          <FieldLabel htmlFor="message-title" className="text-subhead text-ink">
            Title
          </FieldLabel>
          <Input id="message-title" value={form.title} onChange={(e) => form.setTitle(e.target.value)} onBlur={() => form.touch("title")} aria-invalid={!!titleError} aria-describedby="message-title-meta" />
          <div id="message-title-meta" className="flex justify-between gap-3 text-footnote text-ink2">
            {titleError ? <FieldError>{titleError}</FieldError> : <span />}
            <span className="tabular shrink-0">{countText(form.title, TITLE_MAX)}</span>
          </div>
        </Field>
        <Field>
          <FieldLabel htmlFor="message-body" className="text-subhead text-ink">
            Message
          </FieldLabel>
          <Textarea id="message-body" value={form.body} onChange={(e) => form.setBody(e.target.value)} onBlur={() => form.touch("body")} aria-invalid={!!bodyError} aria-describedby="message-body-meta" className="min-h-28" />
          <div id="message-body-meta" className="flex justify-between gap-3 text-footnote text-ink2">
            {bodyError ? <FieldError>{bodyError}</FieldError> : <span />}
            <span className="tabular shrink-0">{countText(form.body, BODY_MAX)}</span>
          </div>
        </Field>
        <Field>
          <FieldLabel htmlFor="message-link" className="text-subhead text-ink">
            Opens
          </FieldLabel>
          <NativeSelect id="message-link" value={form.link} onChange={(e) => form.setLink(e.target.value)}>
            {ANNOUNCEMENT_LINKS.map((l) => (
              <option key={l.route} value={l.route}>
                {l.label}
              </option>
            ))}
          </NativeSelect>
          <p className="text-footnote text-ink2">The screen a tap on the message opens.</p>
        </Field>
      </section>
      <section aria-labelledby="part-when" className="grid gap-3">
        <h3 id="part-when" className="text-headline">
          When it goes
        </h3>
        <div className="flex items-start justify-between gap-4 rounded-lg bg-card2 p-3.5">
          <div className="min-w-0">
            <p id={urgentId} className="text-subhead">
              Send now, even in quiet hours
            </p>
            <p className="text-footnote text-ink2">Off: people in quiet hours get the push when theirs end. On: it goes out at once. People who turned messages off still don't get it. Keep it for things that can't wait.</p>
          </div>
          <Switch checked={form.urgent} onCheckedChange={form.setUrgent} aria-labelledby={urgentId} />
        </div>
      </section>
      {!online ? <InlineMessage warn message="You're offline. Connect to the internet to send." /> : null}
    </form>
  );
}
