import type { ReactNode } from "react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { useShell } from "@/components/layout/shell-context";
import { UserMenuTrigger } from "./user-menu-trigger";

/**
 * The trailing group of the narrow page header: one glass capsule holding the account avatar. `bell` is the
 * reserved slot before it for the notifications button; nothing fills it until the inbox exists.
 * Every control keeps a 44 px target.
 */
export function HeaderCapsule({ bell }: { bell?: ReactNode }) {
  const { user } = useShell();
  return (
    <div className="flex items-center rounded-full bg-card/80 p-0.5 ring-1 ring-line2 backdrop-blur-xl">
      {bell}
      <UserMenuTrigger
        trigger={
          <button type="button" aria-label="Account" className="grid size-11 place-items-center rounded-full outline-none focus-visible:ring-3 focus-visible:ring-ring/40">
            <UserAvatar name={user.name} />
          </button>
        }
      />
    </div>
  );
}
