import { useQueryClient } from "@tanstack/react-query";
import { Fragment, type ReactNode, Suspense, lazy, useEffect, useMemo, useState } from "react";
import { OfflineBanner } from "@/components/feedback/offline-banner";
import { RefetchBar } from "@/components/feedback/refetch-bar";
import { SessionExpiredGate } from "@/components/feedback/session-expired-gate";
import { AppSidebar } from "@/components/navigation/app-sidebar";
import { BottomTabBar } from "@/components/navigation/bottom-tab-bar";
import { SidebarInset, SidebarProvider } from "@/components/ui/sidebar";
import { TooltipProvider } from "@/components/ui/tooltip";
import { useRadioKeys } from "@/hooks/use-radio-keys";
import { startOutbox } from "@/lib/outbox";
import { NewEntryLoading } from "./new-entry-loading";
import { type NewEntryIntent, ShellContext, type ShellContextValue } from "./shell-context";

// The New entry dialog loads on first open, not with every signed-in page.
const NewEntryDialog = lazy(() => import("./new-entry-dialog").then((m) => ({ default: m.NewEntryDialog })));

/**
 * The signed-in frame (design.md, Navigation).
 * - 1024 px and up: a floating sidebar (collapses to icons) and the page beside it.
 * - Under 1024 px: no sidebar; the app-style bottom tab bar and New entry button.
 * Features plug in through props from the `_app` route: the user, sign-out,
 * and the New entry content.
 */
export function AppShell({
  user,
  signOut,
  signingOut,
  reviewCount = 0,
  hasUnread = false,
  newEntry,
  children,
}: {
  user: ShellContextValue["user"];
  signOut: () => void;
  signingOut: boolean;
  reviewCount?: number;
  hasUnread?: boolean;
  /** The New entry form; `close` shuts the dialog after saving, `intent` presets it (null: a blank entry). */
  newEntry: (close: () => void, intent: NewEntryIntent | null) => ReactNode;
  children: ReactNode;
}) {
  const queryClient = useQueryClient();
  const [entryOpen, setEntryOpen] = useState(false);
  // Saves waiting for the connection go out on reconnect and on return to the tab (issue #56).
  useEffect(() => startOutbox(queryClient), [queryClient]);
  // Radio groups everywhere: one tab stop, arrow keys, Home and End.
  useRadioKeys();
  const [entryLoaded, setEntryLoaded] = useState(false);
  // What this opening of New entry is for; each opening gets a fresh form (the key), so a preset always shows.
  const [entry, setEntry] = useState<{ intent: NewEntryIntent | null; n: number }>({ intent: null, n: 0 });
  const value = useMemo<ShellContextValue>(
    () => ({ user, signOut, signingOut, reviewCount, hasUnread, openNewEntry: (intent?: NewEntryIntent) => {
      setEntry((e) => ({ intent: intent ?? null, n: e.n + 1 }));
      setEntryLoaded(true);
      setEntryOpen(true);
    } }),
    [user, signOut, signingOut, reviewCount, hasUnread],
  );

  return (
    <ShellContext.Provider value={value}>
      <TooltipProvider delayDuration={300}>
        <SidebarProvider>
          <AppSidebar />
          <SidebarInset className="min-w-0 bg-background">
            {/* Room under the content for the bottom bar on smaller windows. */}
            <div className="app-page pb-[calc(7rem+env(safe-area-inset-bottom))] lg:pb-16 lg:pl-[clamp(0.5rem,1.5vw,1.5rem)]">
              <OfflineBanner />
              {children}
            </div>
          </SidebarInset>
          <BottomTabBar />
        </SidebarProvider>
        {entryLoaded ? (
          <Suspense fallback={entryOpen ? <NewEntryLoading onClose={() => setEntryOpen(false)} /> : null}>
            <NewEntryDialog open={entryOpen} onOpenChange={setEntryOpen}>
              <Fragment key={entry.n}>{newEntry(() => setEntryOpen(false), entry.intent)}</Fragment>
            </NewEntryDialog>
          </Suspense>
        ) : null}
        <RefetchBar />
        <SessionExpiredGate email={user.email || null} />
      </TooltipProvider>
    </ShellContext.Provider>
  );
}
