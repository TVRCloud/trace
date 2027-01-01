import { useQueryClient } from "@tanstack/react-query";
import { Fragment, type ReactNode, Suspense, lazy, useCallback, useEffect, useMemo, useState } from "react";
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
// The command palette (cmdk) loads the first time it opens.
const CommandPalette = lazy(() => import("@/components/navigation/command-palette").then((m) => ({ default: m.CommandPalette })));

/**
 * The signed-in frame (design.md, App shell).
 * - 48rem and up: a floating sidebar (a rail of icons when collapsed or under 64rem) and the page beside it.
 * - Under 48rem: the sidebar is a sheet opened from the page header; the app-style bottom tab bar and New entry button stay.
 * - ⌘K (Ctrl+K) opens the command palette anywhere.
 * Features plug in through props from the `_app` route: the user, sign-out,
 * and the New entry content.
 */
export function AppShell({
  user,
  signOut,
  signingOut,
  reviewCount,
  hasUnread = false,
  adminPermissions,
  isAdmin = false,
  newEntry,
  children,
}: {
  user: ShellContextValue["user"];
  signOut: () => void;
  signingOut: boolean;
  reviewCount?: number;
  hasUnread?: boolean;
  /** What an admin may open, from /api/admin/me (undefined until known). */
  adminPermissions?: readonly string[];
  /** Show the Admin group (see `showAdmin`). */
  isAdmin?: boolean;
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
  const [paletteOpen, setPaletteOpen] = useState(false);
  const [paletteLoaded, setPaletteLoaded] = useState(false);
  const openSearch = useCallback(() => {
    setPaletteLoaded(true);
    setPaletteOpen(true);
  }, []);
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        setPaletteLoaded(true);
        setPaletteOpen((open) => !open);
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);
  // What this opening of New entry is for; each opening gets a fresh form (the key), so a preset always shows.
  const [entry, setEntry] = useState<{ intent: NewEntryIntent | null; n: number }>({ intent: null, n: 0 });
  const value = useMemo<ShellContextValue>(
    () => ({ user, signOut, signingOut, reviewCount: reviewCount ?? 0, reviewKnown: reviewCount !== undefined, hasUnread, adminPermissions, isAdmin, openSearch, openNewEntry: (intent?: NewEntryIntent) => {
      setEntry((e) => ({ intent: intent ?? null, n: e.n + 1 }));
      setEntryLoaded(true);
      setEntryOpen(true);
    } }),
    [user, signOut, signingOut, reviewCount, hasUnread, adminPermissions, isAdmin, openSearch],
  );

  return (
    <ShellContext.Provider value={value}>
      <TooltipProvider delayDuration={300}>
        <SidebarProvider>
          <AppSidebar />
          <SidebarInset className="app-backdrop min-w-0 bg-transparent">
            {/* Room under the content for the bottom bar on phones. */}
            <div className="app-page overflow-x-clip pb-[calc(7rem+env(safe-area-inset-bottom))] md:pb-16">
              <OfflineBanner />
              {children}
            </div>
          </SidebarInset>
          <BottomTabBar />
        </SidebarProvider>
        {paletteLoaded ? (
          <Suspense fallback={null}>
            <CommandPalette open={paletteOpen} onOpenChange={setPaletteOpen} />
          </Suspense>
        ) : null}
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
