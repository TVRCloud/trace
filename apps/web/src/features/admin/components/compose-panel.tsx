import { useId } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Field, FieldError, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import { Spinner } from "@/components/ui/spinner";
import { Switch } from "@/components/ui/switch";
import { Textarea } from "@/components/ui/textarea";
import { useOnline } from "@/hooks/use-online";
import type { useComposeForm } from "../hooks/use-compose-form";
import { ANNOUNCEMENT_LINKS, BODY_MAX, TITLE_MAX, countText, peopleText } from "../utils/announcement";
import { AdminCard } from "./admin-card";
import { AudienceChoice } from "./audience-choice";
import { PeopleCombobox } from "./people-combobox";

/**
 * The message form (ADR 0038). Errors show once a field is left or Send is pressed, never while typing. The state
 * lives in the page (`form`) so the preview beside it shows the same words. Send is disabled while offline or sending.
 */
export function ComposePanel({ form, count, onSend, sending }: { form: ReturnType<typeof useComposeForm>; count: number; onSend: () => void; sending: boolean }) {
  const online = useOnline();
  const urgentId = useId();
  const titleError = form.shown("title");
  const bodyError = form.shown("body");
  const peopleError = form.shown("people");
  return (
    <AdminCard>
      <form
        className="grid gap-5 p-5"
        noValidate
        aria-label="New message"
        onSubmit={(e) => {
          e.preventDefault();
          onSend();
        }}
      >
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
            {form.audienceQuery.isError ? (
              <Button type="button" variant="secondary" size="sm" className="mt-2" onClick={() => void form.audienceQuery.refetch()}>
                Try again
              </Button>
            ) : null}
          </div>
        ) : null}
        <Field>
          <FieldLabel htmlFor="message-title" className="text-subhead text-ink">
            Title
          </FieldLabel>
          <Input
            id="message-title"
            value={form.title}
            onChange={(e) => form.setTitle(e.target.value)}
            onBlur={() => form.touch("title")}
            aria-invalid={!!titleError}
            aria-describedby="message-title-meta"
          />
          <div id="message-title-meta" className="flex justify-between gap-3 text-caption text-ink2">
            {titleError ? <FieldError>{titleError}</FieldError> : <span />}
            <span className="tabular shrink-0">{countText(form.title, TITLE_MAX)}</span>
          </div>
        </Field>
        <Field>
          <FieldLabel htmlFor="message-body" className="text-subhead text-ink">
            Message
          </FieldLabel>
          <Textarea
            id="message-body"
            value={form.body}
            onChange={(e) => form.setBody(e.target.value)}
            onBlur={() => form.touch("body")}
            aria-invalid={!!bodyError}
            aria-describedby="message-body-meta"
            className="min-h-28"
          />
          <div id="message-body-meta" className="flex justify-between gap-3 text-caption text-ink2">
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
          <p className="text-caption text-ink2">The screen a tap on the message opens.</p>
        </Field>
        <div className="flex items-start justify-between gap-4 rounded-md bg-card2 p-3.5">
          <div className="min-w-0">
            <p id={urgentId} className="text-subhead">
              Urgent: ignore quiet hours
            </p>
            <p className="text-footnote text-ink2">Push goes out even at night. People who turned messages off still don't get it. Keep it for things that can't wait.</p>
          </div>
          <Switch checked={form.urgent} onCheckedChange={form.setUrgent} aria-labelledby={urgentId} />
        </div>
        {!online ? <InlineMessage warn message="You're offline. Connect to the internet to send." /> : null}
        <div className="flex flex-wrap items-center justify-between gap-3 border-t border-line2 pt-4">
          <p className="text-footnote text-ink2" aria-live="polite">
            {count > 0 ? `Goes to ${peopleText(count)}${form.urgent ? ", as urgent" : ""}.` : "No one chosen yet."}
          </p>
          <Button type="submit" size="lg" disabled={!online || sending}>
            {sending ? <Spinner className="size-4" aria-label="Sending" /> : null}
            {sending ? "Sending" : "Send message"}
          </Button>
        </div>
      </form>
    </AdminCard>
  );
}
