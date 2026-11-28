import { useSyncExternalStore } from "react";
import type { SnackbarMessage } from "@/components/ui/snackbar";

// One snackbar for the whole app, so a sheet can close and still offer Undo
// on the screen underneath. Rendered once in the root layout.

let current: SnackbarMessage | null = null;
const listeners = new Set<() => void>();
const emit = () => listeners.forEach((l) => l());

export const snackbar = {
  show(text: string, action?: SnackbarMessage["action"]) {
    current = { id: Date.now(), text, action };
    emit();
  },
  hide() {
    current = null;
    emit();
  },
};

export function useSnackbar(): SnackbarMessage | null {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => listeners.delete(l);
    },
    () => current,
  );
}
