import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { MessageSquarePlus, Search, Users } from "lucide-react";
import { useId, useState } from "react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { CardError } from "@/components/feedback/card-error";
import { EmptyState } from "@/components/feedback/empty-state";
import { SkeletonRows } from "@/components/feedback/skeleton-rows";
import { Button, buttonVariants } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";
import { type AdminUser, adminMeQuery, adminUsersQuery } from "../api/admin-api";
import { useDebounced } from "../hooks/use-debounced";
import { canSendMessages } from "../utils/admin-links";
import { relativeTime } from "../utils/relative-time";

const joined = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium" });

function Row({ user, canMessage }: { user: AdminUser; canMessage: boolean }) {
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
      {canMessage ? (
        <Link
          to="/admin/messages"
          search={{ to: user.email }}
          aria-label={`Send a message to ${user.name}`}
          className={cn(buttonVariants({ variant: "secondary", size: "icon" }), "shrink-0 sm:w-auto sm:px-4")}
        >
          <MessageSquarePlus aria-hidden="true" />
          <span className="hidden sm:inline">Send message</span>
        </Link>
      ) : null}
    </li>
  );
}

function Page({ q, before, onMore, canMessage }: { q: string; before?: number; onMore?: (next: number) => void; canMessage: boolean }) {
  // The first page keeps the last answer on screen while a new search loads (no flash back to a skeleton).
  const { data, isPending, isError, error, refetch, isRefetching, isPlaceholderData } = useQuery({
    ...adminUsersQuery(q, before),
    placeholderData: before ? undefined : keepPreviousData,
  });
  if (isPending) return <SkeletonRows count={before ? 3 : 6} label="Loading users" className="-mx-3" />;
  if (isError || !data) return <CardError error={error} what="load users" onRetry={() => void refetch()} retrying={isRefetching} className="my-3" />;
  if (!before && data.users.length === 0) {
    return q ? (
      <p className="py-8 text-center text-body-sm text-ink2">No users match “{q}”. Try part of a name or email.</p>
    ) : (
      <EmptyState icon={Users} title="No users yet" body="People who create an account appear here." />
    );
  }
  return (
    <div aria-busy={isPlaceholderData} className={cn("transition-opacity", isPlaceholderData && "opacity-60")}>
      {!before ? (
        <p className="pt-2 text-caption2 text-ink3" aria-live="polite">
          {data.total} {data.total === 1 ? "user" : "users"}
          {q ? ` matching “${q}”` : ""}
        </p>
      ) : null}
      <ul className="divide-y divide-line2">
        {data.users.map((u) => (
          <Row key={u.id} user={u} canMessage={canMessage} />
        ))}
      </ul>
      {data.nextBefore && onMore ? (
        <div className="pt-3">
          <Button variant="secondary" onClick={() => onMore(data.nextBefore!)}>
            Show more
          </Button>
        </div>
      ) : null}
    </div>
  );
}

/**
 * Every user (ADR 0021): name, email, role, joined, last active. Never their
 * accounts or money. Needs users.read; every view goes into the activity log.
 */
export function UsersList() {
  const [query, setQuery] = useState("");
  const q = useDebounced(query.trim());
  const [pages, setPages] = useState<number[]>([]);
  const searchId = useId();
  const { data: me } = useQuery(adminMeQuery);
  const canMessage = me ? canSendMessages(me.permissions) : false;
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
        {/* One first page for every search, so it can keep showing the last results while the next load. */}
        <Page q={q} canMessage={canMessage} onMore={(next) => setPages([next])} />
        {pages.map((before, i) => (
          <Page key={`${q}-${before}`} q={q} canMessage={canMessage} before={before} onMore={i === pages.length - 1 ? (next) => setPages([...pages, next]) : undefined} />
        ))}
      </div>
    </section>
  );
}
