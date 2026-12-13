/** /admin/messages?to=<email>: the person to preselect (from Users > Send message). A plain validator, no zod in the route. */
export type MessagesSearch = { to?: string };

const EMAIL_MAX = 254;

export function parseMessagesSearch(search: Record<string, unknown>): MessagesSearch {
  const to = typeof search.to === "string" ? search.to.trim() : "";
  return to.length >= 3 && to.length <= EMAIL_MAX && to.includes("@") ? { to } : {};
}
