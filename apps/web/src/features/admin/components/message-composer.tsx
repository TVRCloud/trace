import { useState } from "react";
import { useComposeForm } from "../hooks/use-compose-form";
import { useSendAnnouncement } from "../hooks/use-send-announcement";
import { confirmCopy } from "../utils/announcement";
import { AnnouncementHistory } from "./announcement-history";
import { ComposePanel } from "./compose-panel";
import { ConfirmChangeDialog } from "./confirm-change-dialog";

/**
 * The form and the history. The form keeps a readable line length (max-w-3xl); the history uses the full width. Send
 * checks the form, focuses the first problem (the real input, by id), then asks to confirm.
 */
export function MessageComposer({ preselect }: { preselect?: string | undefined }) {
  const form = useComposeForm(preselect);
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
      const id = first === "people" ? (form.audience === "all" ? "audience-error" : "message-people") : `message-${first}`;
      document.getElementById(id)?.focus();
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
        ...(form.urgent ? { urgent: true } : {}),
        ...(form.audience === "users" ? { userIds: form.people.map((p) => p.id) } : {}),
      },
      { onSettled: () => setConfirming(false) },
    );

  return (
    <div className="grid gap-8">
      <div className="w-full max-w-3xl">
        <ComposePanel form={form} count={count} onSend={onSend} sending={send.isPending} />
      </div>
      <AnnouncementHistory />
      <ConfirmChangeDialog change={confirming ? confirmCopy(form.audience, count, form.urgent) : null} onConfirm={confirm} onCancel={() => setConfirming(false)} pending={send.isPending} />
    </div>
  );
}
