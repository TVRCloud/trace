import { type ReactElement, Suspense, cloneElement, lazy, useState } from "react";

// The account menu's code (Radix dropdown + positioning, ~30 KB) loads on the
// first press, not with the page: until then the trigger is a plain button.
const UserMenu = lazy(() => import("./user-menu").then((m) => ({ default: m.UserMenu })));

export function UserMenuTrigger({
  trigger,
  side,
  align,
}: {
  trigger: ReactElement<{ onClick?: () => void; "aria-haspopup"?: string }>;
  side?: "top" | "bottom" | "right";
  align?: "start" | "end";
}) {
  const [armed, setArmed] = useState(false);
  if (!armed) return cloneElement(trigger, { onClick: () => setArmed(true), "aria-haspopup": "menu" });
  return (
    <Suspense fallback={trigger}>
      <UserMenu trigger={trigger} side={side} align={align} defaultOpen />
    </Suspense>
  );
}
