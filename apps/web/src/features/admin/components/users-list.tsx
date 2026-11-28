import { useQuery } from "@tanstack/react-query";
import { Search, Users } from "lucide-react";
import { useId, useState } from "react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { EmptyState } from "@/components/feedback/empty-state";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Skeleton } from "@/components/ui/skeleton";
import { type AdminUser, adminUsersQuery } from "../api/admin-api";
import { useStepUp } from "../hooks/use-step-up";
import { StepUpDialog } from "./step-up-dialog";
import { useDebounced } from "../hooks/use-debounced";
import { relativeTime } from "../utils/relative-time";

const joined = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium" });

function Row({ user }: { user: AdminUser }) {
  return (
    <li className="flex items-center gap-3 py-3">
      <UserAvatar name={user.name} className="size-10 shrink-0" />
      <div className="min-w-0 flex-1">
        <div className="flex items-center gap-2">
          <p className="truncate text-subhead">{user.name}</p>
          {user.role === "admin" ? <span className="shrink-0 rounded-full bg-card2 px-2 py-0.5 text-caption2 text-link">Admin</span> : null}
        </div>
        <p className="truncate text-footnote text-ink2">{user.email}</p>
      </div>
      <div className="hidden shrink-0 text-right sm:block">
        <p className="text-footnote text-ink2">Joined {joined.format(user.createdAt)}</p>
        <p className="text-caption2 text-ink3">{user.lastActiveAt ? `Active ${relativeTime(user.lastActiveAt, Date.now())}` : "Never active"}</p>
      </div>
    </li>
  );
}

type Run = <T>(action: () => Promise<T>) => Promise<T>;

function Page({ q, before, onMore, run }: { q: string; before?: number; onMore?: (next: number) => void; run: Run }) {
  const options = adminUsersQuery(q, before);
  // A 428 opens "Confirm it's you"; the query resumes once confirmed.
  const { data, isPending, isError, refetch } = useQuery({ ...options, queryFn: (ctx) => run(async () => options.queryFn!(ctx)) });
  if (isPending) return <Skeleton className="my-2 h-48 rounded-lg" aria-label="Loading users" />;
  if (isError || !data) {
    return (
      <p role="alert" className="py-4 text-body-sm text-ink2">
        Couldn't load users.{" "}
        <button type="button" className="font-semibold text-link underline-offset-4 hover:underline" onClick={() => void refetch()}>
          Try again
        </button>
      </p>
    );
  }
  if (!before && data.users.length === 0) {
    return q ? (
      <p className="py-8 text-center text-body-sm text-ink2">No users match “{q}”. Try part of a name or email.</p>
    ) : (
      <EmptyState icon={Users} title="No users yet" body="People who create an account appear here." />
    );
  }
  return (
    <>
      {!before ? (
        <p className="pt-2 text-caption2 text-ink3" aria-live="polite">
          {data.total} {data.total === 1 ? "user" : "users"}
          {q ? ` matching “${q}”` : ""}
        </p>
      ) : null}
      <ul className="divide-y divide-line2">
        {data.users.map((u) => (
          <Row key={u.id} user={u} />
        ))}
      </ul>
      {data.nextBefore && onMore ? (
        <div className="pt-3">
          <Button variant="secondary" onClick={() => onMore(data.nextBefore!)}>
            Show more
          </Button>
        </div>
      ) : null}
    </>
  );
}

/**
 * Every user (ADR 0021): name, email, role, joined, last active. Never their
 * accounts or money. Needs users.read and a password confirmed in the last
 * 10 minutes; every view goes into the activity log.
 */
export function UsersList() {
  const [query, setQuery] = useState("");
  const q = useDebounced(query.trim());
  const [pages, setPages] = useState<number[]>([]);
  const searchId = useId();
  const { run, dialog } = useStepUp();
  return (
    <section className="grid gap-3" aria-label="Users">
      <div className="relative">
        <label htmlFor={searchId} className="sr-only">
          Search users
        </label>
        <Search className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-ink3" aria-hidden="true" />
        <Input
          id={searchId}
          type="search"
          value={query}
          onChange={(e) => {
            setQuery(e.target.value);
            setPages([]);
          }}
          placeholder="Search by name or email"
          className="h-11 rounded-full pl-9"
        />
      </div>
      <div className="rounded-xl bg-card px-5 py-1 ring-1 ring-line2">
        <Page key={`first-${q}`} q={q} run={run} onMore={(next) => setPages([next])} />
        {pages.map((before, i) => (
          <Page key={`${q}-${before}`} q={q} before={before} run={run} onMore={i === pages.length - 1 ? (next) => setPages([...pages, next]) : undefined} />
        ))}
      </div>
      <StepUpDialog {...dialog} />
    </section>
  );
}
