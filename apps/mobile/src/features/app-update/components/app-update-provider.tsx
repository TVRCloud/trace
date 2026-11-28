import { type ReactNode, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { AppState } from "react-native";
import { Haptics } from "@/lib/haptics";
import { reporter } from "@/lib/telemetry/reporter";
import {
  currentBuild,
  downloadUpdate,
  fetchLatestRelease,
  installUpdate,
  type LatestRelease,
  openInstallPermission,
  removeDownloads,
  UpdateError,
  updateStore,
  updatesSupported,
} from "../api/app-update";
import { AppUpdateContext, type AppUpdateState, type UpdatePhase } from "../hooks/use-app-update";
import { isCheckDue, isNewerBuild, shouldOffer } from "../utils/update-rules";
import { UpdateSheet } from "./update-sheet";
import { UpdatedNote } from "./updated-note";

/**
 * In-app updates (ADR 0023, after the original app's update flow): checks at
 * launch and on return to the app at most every 12 hours (only in our own
 * Android builds), offers a newer build through the banner and the sheet, and
 * announces once "Updated to version x" after an update.
 */
export function AppUpdateProvider({ children }: { children: ReactNode }) {
  const [latest, setLatest] = useState<LatestRelease | null>(null);
  const [dismissed, setDismissed] = useState(updateStore.dismissedBuild);
  const [phase, setPhase] = useState<UpdatePhase>({ kind: "idle" });
  const [sheetOpen, setSheetOpen] = useState(false);
  const [justUpdated] = useState(() => (updatesSupported ? updateStore.takeJustUpdated() : null));
  const abort = useRef<AbortController | null>(null);

  const check = useCallback(async (manual: boolean) => {
    if (!updatesSupported) return;
    if (!manual && !isCheckDue(updateStore.lastCheckedAt(), Date.now())) return;
    if (manual) setPhase({ kind: "checking" });
    try {
      const release = await fetchLatestRelease();
      updateStore.setLastCheckedAt(Date.now());
      setLatest(release);
      if (manual) setPhase(release && isNewerBuild(release.build, currentBuild()) ? { kind: "ready" } : { kind: "up-to-date" });
    } catch {
      // An automatic check fails silently; a manual one says so.
      if (manual) setPhase({ kind: "offline" });
    }
  }, []);

  useEffect(() => {
    void check(false);
    const sub = AppState.addEventListener("change", (state) => state === "active" && void check(false));
    return () => sub.remove();
  }, [check]);

  const download = useCallback(async () => {
    if (!latest) return;
    abort.current = new AbortController();
    setPhase({ kind: "downloading", progress: 0 });
    try {
      const file = await downloadUpdate(latest, (progress) => setPhase({ kind: "downloading", progress }), abort.current.signal);
      setPhase({ kind: "installing" });
      Haptics.success();
      await installUpdate(file);
      // Android takes over; if the person backs out, they can try again.
      setPhase({ kind: "ready" });
    } catch (error) {
      removeDownloads();
      if (abort.current?.signal.aborted) {
        setPhase({ kind: "ready" });
        return;
      }
      Haptics.warn();
      if (!(error instanceof UpdateError)) reporter.captureError(error, { tags: { source: "app-update" } });
      setPhase({
        kind: "failed",
        message: error instanceof UpdateError ? error.message : "Couldn't download the update. Check your connection and try again.",
      });
    } finally {
      abort.current = null;
    }
  }, [latest]);

  const state = useMemo<AppUpdateState>(() => {
    const build = currentBuild();
    return {
      supported: updatesSupported,
      latest,
      offer: latest && shouldOffer(latest.build, build, dismissed) ? latest : null,
      phase,
      sheetOpen,
      checkNow: () => void check(true),
      openSheet: () => {
        setPhase((p) => (p.kind === "downloading" || p.kind === "installing" ? p : { kind: "ready" }));
        setSheetOpen(true);
      },
      closeSheet: () => {
        abort.current?.abort();
        setSheetOpen(false);
      },
      dismiss: () => {
        if (!latest) return;
        updateStore.dismiss(latest.build);
        setDismissed(latest.build);
        setSheetOpen(false);
      },
      download: () => void download(),
      cancel: () => abort.current?.abort(),
      openPermission: () => void openInstallPermission().catch(() => {}),
    };
  }, [latest, dismissed, phase, sheetOpen, check, download]);

  return (
    <AppUpdateContext.Provider value={state}>
      {children}
      {latest ? <UpdateSheet /> : null}
      {justUpdated ? <UpdatedNote version={justUpdated} /> : null}
    </AppUpdateContext.Provider>
  );
}
