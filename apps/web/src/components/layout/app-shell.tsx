import { type ReactNode, Suspense, lazy, useMemo, useState } from "react";
import { AppSidebar } from "@/components/navigation/app-sidebar";
import { BottomTabBar } from "@/components/navigation/bottom-tab-bar";
import { SidebarInset, SidebarProvider } from "@/components/ui/sidebar";
import { TooltipProvider } from "@/components/ui/tooltip";
import { ShellContext, type ShellContextValue } from "./shell-context";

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
  newEntry,
  children,
}: {
  user: ShellContextValue["user"];
  signOut: () => void;
  signingOut: boolean;
  reviewCount?: number;
  /** The New entry form; `close` shuts the dialog after saving. */
  newEntry: (close: () => void) => ReactNode;
  children: ReactNode;
}) {
  const [entryOpen, setEntryOpen] = useState(false);
  const [entryLoaded, setEntryLoaded] = useState(false);
  const value = useMemo<ShellContextValue>(
    () => ({ user, signOut, signingOut, reviewCount, openNewEntry: () => {
      setEntryLoaded(true);
      setEntryOpen(true);
    } }),
    [user, signOut, signingOut, reviewCount],
  );

  return (
    <ShellContext.Provider value={value}>
      <TooltipProvider delayDuration={300}>
        <SidebarProvider>
          <AppSidebar />
          <SidebarInset className="min-w-0 bg-background">
            {/* Room under the content for the bottom bar on smaller windows. */}
            <div className="app-page pb-[calc(7rem+env(safe-area-inset-bottom))] lg:pb-16 lg:pl-[clamp(0.5rem,1.5vw,1.5rem)]">{children}</div>
          </SidebarInset>
          <BottomTabBar />
        </SidebarProvider>
        {entryLoaded ? (
          <Suspense>
            <NewEntryDialog open={entryOpen} onOpenChange={setEntryOpen}>
              {newEntry(() => setEntryOpen(false))}
            </NewEntryDialog>
          </Suspense>
        ) : null}
      </TooltipProvider>
    </ShellContext.Provider>
  );
}
