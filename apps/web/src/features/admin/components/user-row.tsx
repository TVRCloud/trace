import { useNavigate } from "@tanstack/react-router";
import { Copy, MessageSquarePlus } from "lucide-react";
import { toast } from "sonner";
import { UserAvatar } from "@/components/brand/user-avatar";
import { ActionMenu } from "@/components/ui/action-menu";
import { Badge } from "@/components/ui/badge";
import { TableCell, TableRow } from "@/components/ui/table";
import type { AdminUser } from "../api/admin-api";
import { relativeTime } from "../utils/relative-time";

const joined = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium" });
const exact = new Intl.DateTimeFormat("en-IN", { dateStyle: "medium", timeStyle: "short" });

/** One person: who, role, when they joined and were last here, and the ••• menu (Send message opens Messages with them chosen). */
export function UserRow({ user, canMessage, now }: { user: AdminUser; canMessage: boolean; now: number }) {
  const navigate = useNavigate();
  return (
    <TableRow>
      <TableCell>
        <div className="flex min-w-0 items-center gap-3">
          <UserAvatar name={user.name} className="size-10" />
          <div className="min-w-0">
            <p className="flex items-center gap-2 text-subhead">
              <span className="truncate">{user.name}</span>
              {user.role === "admin" ? <Badge variant="accent" className="sm:hidden">Admin</Badge> : null}
            </p>
            <p className="truncate text-footnote text-ink2">{user.email}</p>
          </div>
        </div>
      </TableCell>
      <TableCell className="hidden sm:table-cell">{user.role === "admin" ? <Badge variant="accent">Admin</Badge> : <Badge>Member</Badge>}</TableCell>
      <TableCell className="hidden whitespace-nowrap text-ink2 sm:table-cell">
        <time dateTime={new Date(user.createdAt).toISOString()}>{joined.format(user.createdAt)}</time>
      </TableCell>
      <TableCell className="hidden whitespace-nowrap text-ink2 md:table-cell">
        {user.lastActiveAt ? (
          <time dateTime={new Date(user.lastActiveAt).toISOString()} title={exact.format(user.lastActiveAt)}>
            {relativeTime(user.lastActiveAt, now)}
          </time>
        ) : (
          "Never"
        )}
      </TableCell>
      <TableCell className="w-px py-1 pr-2">
        <ActionMenu
          label={`More for ${user.name}`}
          items={[
            {
              icon: MessageSquarePlus,
              label: "Send message",
              disabled: !canMessage,
              reason: canMessage ? null : "You need permission to send messages.",
              onSelect: () => void navigate({ to: "/admin/messages", search: { to: user.email } }),
            },
            {
              icon: Copy,
              label: "Copy email",
              onSelect: () => {
                void navigator.clipboard?.writeText(user.email).then(
                  () => toast.success("Email copied"),
                  () => toast.error("Couldn't copy. Select the email and copy it."),
                );
              },
            },
          ]}
        />
      </TableCell>
    </TableRow>
  );
}
