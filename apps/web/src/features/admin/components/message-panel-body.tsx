import { useState } from "react";
import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { useOnline } from "@/hooks/use-online";
import { useComposeForm } from "../hooks/use-compose-form";
import { useSendAnnouncement } from "../hooks/use-send-announcement";
import { useSendPreview } from "../hooks/use-send-preview";
import { confirmCopy, peopleText } from "../utils/announcement";
import { ComposeForm } from "./compose-form";
import { ConfirmChangeDialog } from "./confirm-change-dialog";
import { SendSummary } from "./send-summary";

/** The panel's content: the form, "What will happen", and Send. Mounted fresh each time the panel opens, so it starts empty. */
export function MessagePanelBody({ preselect, onSent }: { preselect?: string | undefined; onSent: (id: string) => void }) {
  const form = useComposeForm(preselect);
  const online = useOnline();
  const [confirming, setConfirming] = useState(false);
  const send = useSendAnnouncement((sent) => {
    setConfirming(false);
    onSent(sent.id);
  });
  const summary = useSendPreview(form.audience, form.people, form.urgent);
  const chosen = form.audience === "all" ? (form.everyone ?? 0) > 0 : form.people.length > 0;
  const count = summary.preview && !summary.stale ? summary.preview.recipients : form.audience === "all" ? (form.everyone ?? 0) : form.people.length;

  const submit = () =>
    send.mutate({
      title: form.title.trim(),
      body: form.body.trim(),
      link: form.link,
      audience: form.audience,
      ...(form.urgent ? { urgent: true } : {}),
      ...(form.audience === "users" ? { userIds: form.people.map((p) => p.id) } : {}),
    });
  const onSend = () => {
    form.touchAll();
    const first = (["title", "body", "people"] as const).find((f) => form.errors[f]);
    if (first) {
      document.getElementById(first === "people" ? (form.audience === "all" ? "audience-error" : "message-people") : `message-${first}`)?.focus();
      return;
    }
    // A message to everyone is the one that can't be taken back at scale: confirm it.
    if (form.audience === "all") setConfirming(true);
    else submit();
  };

  return (
    <div className="grid grid-cols-1 items-start gap-8 p-5 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
      <ComposeForm form={form} onSend={onSend} />
      <aside aria-label="Before you send" className="grid content-start gap-4 lg:sticky lg:top-5">
        <SendSummary state={summary} urgent={form.urgent} chosen={chosen} />
        <Button type="submit" form="compose-form" size="lg" disabled={!online || send.isPending}>
          {send.isPending ? <Spinner className="size-4" aria-label="Sending" /> : null}
          {send.isPending ? "Sending" : count > 0 ? `Send to ${peopleText(count)}` : "Send"}
        </Button>
      </aside>
      <ConfirmChangeDialog change={confirming ? confirmCopy(form.audience, count, form.urgent) : null} onConfirm={submit} onCancel={() => setConfirming(false)} pending={send.isPending} />
    </div>
  );
}
