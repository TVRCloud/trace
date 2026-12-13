import { useQuery } from "@tanstack/react-query";
import { Check, Search, X } from "lucide-react";
import { useId, useState } from "react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { CardError } from "@/components/feedback/card-error";
import { Input } from "@/components/ui/input";
import { adminUsersQuery } from "../api/admin-api";
import { useDebounced } from "../hooks/use-debounced";
import { MAX_PEOPLE, type Person, peopleText } from "../utils/announcement";

/** Search-as-you-type over the users list, with the chosen people as removable chips. */
export function UserPicker({
  people,
  onAdd,
  onRemove,
  error,
  onBlur,
}: {
  people: readonly Person[];
  onAdd: (person: Person) => void;
  onRemove: (id: string) => void;
  error?: string;
  onBlur: () => void;
}) {
  const [text, setText] = useState("");
  const q = useDebounced(text.trim());
  const searchId = "message-people";
  const errorId = useId();
  const full = people.length >= MAX_PEOPLE;
  const { data, isPending, isError, error: loadError, refetch, isRefetching } = useQuery({ ...adminUsersQuery(q), enabled: q.length >= 2 });
  const chosen = new Set(people.map((p) => p.id));

  return (
    <div className="grid gap-3">
      {people.length > 0 ? (
        <ul className="flex flex-wrap gap-2" aria-label="Chosen people">
          {people.map((p) => (
            <li key={p.id} className="flex min-h-9 items-center gap-1 rounded-full bg-card2 py-0.5 pr-1 pl-3 text-footnote">
              <span className="max-w-[min(16rem,60vw)] truncate">{p.name}</span>
              <button
                type="button"
                onClick={() => onRemove(p.id)}
                aria-label={`Remove ${p.name}`}
                className="grid size-8 place-items-center rounded-full text-ink2 outline-none hover:bg-card focus-visible:ring-3 focus-visible:ring-ring/40"
              >
                <X className="size-4" aria-hidden="true" />
              </button>
            </li>
          ))}
        </ul>
      ) : null}
      <p className="text-caption text-ink2" aria-live="polite">
        {peopleText(people.length)} chosen{full ? `, the most you can send to at once (${MAX_PEOPLE})` : ""}
      </p>
      <div className="relative">
        <label htmlFor={searchId} className="sr-only">
          Search people by name or email
        </label>
        <Search className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-ink3" aria-hidden="true" />
        <Input
          id={searchId}
          type="search"
          value={text}
          onChange={(e) => setText(e.target.value)}
          onBlur={onBlur}
          disabled={full}
          placeholder="Search by name or email"
          aria-invalid={!!error}
          aria-describedby={error ? errorId : undefined}
          className="h-11 rounded-full pl-9"
        />
      </div>
      {error ? (
        <p id={errorId} role="alert" className="text-footnote text-destructive">
          {error}
        </p>
      ) : null}
      {q.length >= 2 ? (
        isPending ? (
          <p className="px-1 text-footnote text-ink2" role="status">
            Searching
          </p>
        ) : isError || !data ? (
          <CardError error={loadError} what="search people" onRetry={() => void refetch()} retrying={isRefetching} />
        ) : data.users.length === 0 ? (
          <p className="px-1 text-footnote text-ink2">No one matches “{q}”. Try part of a name or email.</p>
        ) : (
          <ul className="divide-y divide-line2 rounded-md ring-1 ring-line2" aria-label="Search results">
            {data.users.map((u) => (
              <li key={u.id}>
                <button
                  type="button"
                  disabled={chosen.has(u.id) || full}
                  onClick={() => onAdd({ id: u.id, name: u.name, email: u.email })}
                  className="flex min-h-14 w-full items-center gap-3 px-3 py-2 text-left outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40 disabled:opacity-50"
                >
                  <UserAvatar name={u.name} />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-body-sm">{u.name}</span>
                    <span className="block truncate text-footnote text-ink2">{u.email}</span>
                  </span>
                  {chosen.has(u.id) ? (
                    <span className="flex shrink-0 items-center gap-1 text-footnote text-ink2">
                      <Check className="size-4" aria-hidden="true" /> Added
                    </span>
                  ) : null}
                </button>
              </li>
            ))}
          </ul>
        )
      ) : null}
    </div>
  );
}
