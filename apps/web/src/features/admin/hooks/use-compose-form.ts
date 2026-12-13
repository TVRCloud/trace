import { useQuery } from "@tanstack/react-query";
import { useCallback, useEffect, useReducer, useRef, useState } from "react";
import { announcementAudienceQuery, adminUsersQuery } from "../api/admin-api";
import { type Audience, type ComposeErrors, type Person, validateCompose } from "../utils/announcement";
import { pickerReducer } from "../utils/people-picker";
import { normalizeTerm } from "../utils/search-term";

export type ComposeField = "title" | "body" | "people";

/**
 * The compose form's state: fields, which errors are on show (after a field is left or Send is pressed, not while
 * typing), and the "Everyone" size. `preselect` is an email from Users > Send message: its exact match, looked up
 * through the users list, becomes a chosen person once.
 */
export function useComposeForm(preselect?: string) {
  const [title, setTitle] = useState("");
  const [body, setBody] = useState("");
  const [link, setLink] = useState("/notifications");
  const [audience, setAudience] = useState<Audience>(preselect ? "users" : "all");
  const [urgent, setUrgent] = useState(false);
  const [people, dispatch] = useReducer(pickerReducer, [] as readonly Person[]);
  const [touched, setTouched] = useState<Partial<Record<ComposeField, boolean>>>({});
  const audienceQuery = useQuery(announcementAudienceQuery);
  const everyone = audienceQuery.data?.all ?? null;
  const errors: ComposeErrors = validateCompose({ title, body, audience, people: [...people] }, everyone);
  const shown = (field: ComposeField) => (touched[field] ? errors[field] : undefined);

  const lookup = useQuery({ ...adminUsersQuery(normalizeTerm(preselect ?? "")), enabled: !!preselect });
  const done = useRef(false);
  useEffect(() => {
    if (done.current || !preselect || !lookup.data) return;
    done.current = true;
    const match = lookup.data.users.find((u) => u.email.toLowerCase() === preselect.toLowerCase());
    if (match) dispatch({ type: "add", person: { id: match.id, name: match.name, email: match.email } });
  }, [preselect, lookup.data]);

  const touch = useCallback((field: ComposeField) => setTouched((t) => (t[field] ? t : { ...t, [field]: true })), []);
  const reset = useCallback(() => {
    setTitle("");
    setBody("");
    setLink("/notifications");
    setAudience("all");
    setUrgent(false);
    dispatch({ type: "clear" });
    setTouched({});
  }, []);

  return {
    title, setTitle, body, setBody, link, setLink, audience, setAudience, people,
    urgent, setUrgent,
    togglePerson: (person: Person) => dispatch({ type: "toggle", person }),
    removePerson: (id: string) => dispatch({ type: "remove", id }),
    removeLastPerson: () => dispatch({ type: "removeLast" }),
    clearPeople: () => dispatch({ type: "clear" }),
    everyone, audienceQuery, errors, shown, touch,
    touchAll: () => setTouched({ title: true, body: true, people: true }),
    reset,
    preselecting: !!preselect && lookup.isPending,
  };
}
