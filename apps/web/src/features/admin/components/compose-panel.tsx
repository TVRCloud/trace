import { useState } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Field, FieldError, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import { Spinner } from "@/components/ui/spinner";
import { Textarea } from "@/components/ui/textarea";
import { useOnline } from "@/hooks/use-online";
import { useComposeForm } from "../hooks/use-compose-form";
import { useSendAnnouncement } from "../hooks/use-send-announcement";
import { ANNOUNCEMENT_LINKS, BODY_MAX, TITLE_MAX, confirmCopy, countText } from "../utils/announcement";
import { AudienceChoice } from "./audience-choice";
import { ConfirmChangeDialog } from "./confirm-change-dialog";
import { MessagePreview } from "./message-preview";
import { UserPicker } from "./user-picker";

/**
 * Write and send one message to users (ADR 0038). Errors show once a field is left or Send is pressed; Send opens a
 * confirm that names how many people get it. Sending needs a connection and is never retried by itself.
 */
export function ComposePanel({ preselect }: { preselect?: string }) {
  const form = useComposeForm(preselect);
  const online = useOnline();
  const [confirming, setConfirming] = useState(false);
  const send = useSendAnnouncement(() => {
    setConfirming(false);
    form.reset();
  });
  const count = form.audience === "all" ? (form.everyone ?? 0) : form.people.length;

  const onSend = () => {
    form.touchAll();
    const first = (["title", "body", "people"] as const).find((f) => form.errors[f]);
    if (first) {
      document.getElementById(first === "people" && form.audience === "all" ? "audience-error" : `message-${first}`)?.focus();
      return;
    }
    setConfirming(true);
  };
  const confirm = () =>
    send.mutate(
      {
        title: form.title.trim(),
        body: form.body.trim(),
        link: form.link,
        audience: form.audience,
        ...(form.audience === "users" ? { userIds: form.people.map((p) => p.id) } : {}),
      },
      { onSettled: () => setConfirming(false) },
    );
  const titleError = form.shown("title");
  const bodyError = form.shown("body");
  const peopleError = form.shown("people");

  return (
    <div className="grid gap-5">
      <form
        className="grid gap-5 rounded-xl bg-card p-5 ring-1 ring-line2"
        noValidate
        aria-label="New message"
        onSubmit={(e) => {
          e.preventDefault();
          onSend();
        }}
      >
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
        <AudienceChoice
          value={form.audience}
          onChange={form.setAudience}
          everyone={form.everyone}
          everyoneFailed={form.audienceQuery.isError}
        />
        {form.audience === "users" ? (
          <UserPicker people={form.people} onAdd={form.addPerson} onRemove={form.removePerson} error={peopleError} onBlur={() => form.touch("people")} />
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
        {!online ? <InlineMessage warn message="You're offline. Connect to the internet to send." /> : null}
        <div className="flex justify-end">
          <Button type="submit" size="lg" disabled={!online || send.isPending}>
            {send.isPending ? <Spinner className="size-4" aria-label="Sending" /> : null}
            {send.isPending ? "Sending" : "Send"}
          </Button>
        </div>
      </form>
      <MessagePreview title={form.title} body={form.body} />
      <ConfirmChangeDialog change={confirming ? confirmCopy(form.audience, count) : null} onConfirm={confirm} onCancel={() => setConfirming(false)} pending={send.isPending} />
    </div>
  );
}
