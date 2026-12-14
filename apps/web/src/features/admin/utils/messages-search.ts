/**
 * /admin/messages search: `tab` (Sent or Delivery queue), `id` (the sent message shown in the detail), `to` (an email to
 * preselect from Users > Send message, which opens the New message panel). A plain validator, no zod in the route.
 */
export type MessagesTab = "sent" | "queue";
export type MessagesSearch = { tab?: MessagesTab; id?: string; to?: string };

const EMAIL_MAX = 254;
const ID_MAX = 100;

export function parseMessagesSearch(search: Record<string, unknown>): MessagesSearch {
  const out: MessagesSearch = {};
  if (search.tab === "queue") out.tab = "queue";
  const id = typeof search.id === "string" ? search.id.trim() : "";
  if (id && id.length <= ID_MAX && /^[\w-]+$/.test(id)) out.id = id;
  const to = typeof search.to === "string" ? search.to.trim() : "";
  if (to.length >= 3 && to.length <= EMAIL_MAX && to.includes("@")) out.to = to;
  return out;
}
