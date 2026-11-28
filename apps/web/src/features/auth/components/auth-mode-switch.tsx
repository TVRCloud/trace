import { useNavigate } from "@tanstack/react-router";
import { Tabs, TabsList, TabsTrigger } from "@/components/ui/tabs";

export type AuthMode = "sign-in" | "sign-up";

/** Sign in / Create account switch (accessible tabs, pill style). Keeps the `redirect` target when switching. */
export function AuthModeSwitch({ mode, redirect }: { mode: AuthMode; redirect?: string }) {
  const navigate = useNavigate();
  return (
    <Tabs
      value={mode}
      onValueChange={(value) => {
        void navigate({ to: value === "sign-in" ? "/sign-in" : "/sign-up", search: redirect ? { redirect } : {}, replace: true });
      }}
    >
      <TabsList className="h-12 w-full rounded-full bg-card2 p-1">
        {(
          [
            ["sign-in", "Sign in"],
            ["sign-up", "Create account"],
          ] as const
        ).map(([value, label]) => (
          <TabsTrigger
            key={value}
            value={value}
            className="h-full rounded-full text-body-sm text-ink2 data-active:bg-card data-active:font-semibold data-active:text-ink data-active:shadow-[0_0.125rem_0.5rem_rgb(0_0_0/0.08)] dark:data-active:border-transparent dark:data-active:bg-toast"
          >
            {label}
          </TabsTrigger>
        ))}
      </TabsList>
    </Tabs>
  );
}
