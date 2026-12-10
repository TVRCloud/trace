import { useSyncExternalStore } from "react";

// The session ran out mid-use (states.md section 8). A request that gets a 401
// waits here while the sign-in dialog is open; signing in again releases it
// and the same request is sent again, so no form loses what was typed.

type Waiter = { resolve: () => void; reject: (error: unknown) => void };

let open = false;
let waiters: Waiter[] = [];
const listeners = new Set<() => void>();

function emit() {
  for (const listener of listeners) listener();
}

/** Opens the sign-in dialog (once, however many requests failed) and resolves after signing in again. */
export function waitForSignIn(): Promise<void> {
  return new Promise<void>((resolve, reject) => {
    waiters.push({ resolve, reject });
    if (!open) {
      open = true;
      emit();
    }
  });
}

/** Signed in again: every waiting request is sent again. */
export function signedInAgain() {
  const done = waiters;
  waiters = [];
  open = false;
  emit();
  for (const w of done) w.resolve();
}

/** The person chose to leave (go to the sign-in page): waiting requests fail with `error`. */
export function abandonSignIn(error: unknown) {
  const done = waiters;
  waiters = [];
  open = false;
  emit();
  for (const w of done) w.reject(error);
}

export function useSessionExpired(): boolean {
  return useSyncExternalStore(
    (notify) => {
      listeners.add(notify);
      return () => listeners.delete(notify);
    },
    () => open,
    () => false,
  );
}
