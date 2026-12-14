import { useNavigate } from "@tanstack/react-router";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";

export type AuthMode = "sign-in" | "sign-up";

/**
 * Sign in / Create account switch: an iOS-style segmented control
 * (accessible tabs). Inset track, a raised selected segment with a hairline
 * and soft shadow, so the choice reads clearly in light and dark. Keeps the
 * `redirect` target when switching.
 */
export function AuthModeSwitch({ mode, redirect }: { mode: AuthMode; redirect?: string }) {
  const navigate = useNavigate();
  return (
    <Tabs
      value={mode}
      onValueChange={(value) => {
        void navigate({ to: value === "sign-in" ? "/sign-in" : "/sign-up", search: redirect ? { redirect } : {}, replace: true });
      }}
    >
      <TabsList className="w-full group-data-horizontal/tabs:h-12 gap-1 rounded-full bg-card2 p-1 shadow-[inset_0_0.0625rem_0.125rem_rgb(0_0_0/0.06)] ring-1 ring-line2 dark:bg-background dark:shadow-[inset_0_0.0625rem_0.1875rem_rgb(0_0_0/0.5)]">
        {(
          [
            ["sign-in", "Sign in"],
            ["sign-up", "Create account"],
          ] as const
        ).map(([value, label]) => (
          <TabsTrigger
            key={value}
            value={value}
            className="h-full rounded-full border-0 text-body-sm font-medium text-ink3 transition-[color,background-color,box-shadow] duration-200 hover:text-ink motion-reduce:transition-none data-active:bg-card data-active:font-semibold data-active:text-ink data-active:shadow-[0_0.0625rem_0.1875rem_rgb(0_0_0/0.1),0_0.25rem_0.75rem_rgb(0_0_0/0.06)] data-active:ring-1 data-active:ring-line2 dark:data-active:bg-card2 dark:data-active:shadow-[0_0.0625rem_0.25rem_rgb(0_0_0/0.5)] dark:data-active:ring-white/10"
          >
            {label}
          </TabsTrigger>
        ))}
      </TabsList>
    </Tabs>
  );
}
