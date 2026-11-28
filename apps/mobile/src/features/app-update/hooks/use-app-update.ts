import { createContext, useContext } from "react";
import type { LatestRelease } from "../api/app-update";

export type UpdatePhase =
  | { kind: "idle" }
  | { kind: "checking" }
  | { kind: "up-to-date" }
  | { kind: "offline" }
  | { kind: "ready" }
  | { kind: "downloading"; progress: number }
  | { kind: "verifying" }
  | { kind: "installing" }
  | { kind: "failed"; message: string };

export type AppUpdateState = {
  supported: boolean;
  /** A newer release the person hasn't dismissed, for the banner. */
  offer: LatestRelease | null;
  /** The newest release found by the last check, dismissed or not. */
  latest: LatestRelease | null;
  phase: UpdatePhase;
  sheetOpen: boolean;
  /** Checks now (Profile's button). */
  checkNow: () => void;
  openSheet: () => void;
  closeSheet: () => void;
  /** "Not now": hides the banner until a newer build exists. */
  dismiss: () => void;
  download: () => void;
  cancel: () => void;
  openPermission: () => void;
};

export const AppUpdateContext = createContext<AppUpdateState | null>(null);

/** The in-app update state (ADR 0023); only inside AppUpdateProvider. */
export function useAppUpdate(): AppUpdateState {
  const state = useContext(AppUpdateContext);
  if (!state) throw new Error("useAppUpdate needs AppUpdateProvider");
  return state;
}
