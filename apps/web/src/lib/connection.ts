// Is the API reachable? (states.md section 4: a failed request is the truth,
// the browser's flag alone isn't.) The browser's online/offline events and
// every request's outcome feed one value.

let reachable = typeof navigator === "undefined" ? true : navigator.onLine;
const listeners = new Set<() => void>();

function set(next: boolean) {
  if (next === reachable) return;
  reachable = next;
  for (const listener of listeners) listener();
}

/** A request got an answer (any status). */
export function markReachable() {
  set(true);
}

/** A request got no answer at all (not a timeout: a slow line is still a line). */
export function markUnreachable() {
  set(false);
}

export function isReachable(): boolean {
  return reachable;
}

export function subscribeConnection(listener: () => void): () => void {
  listeners.add(listener);
  const online = () => set(true);
  const offline = () => set(false);
  window.addEventListener("online", online);
  window.addEventListener("offline", offline);
  return () => {
    listeners.delete(listener);
    window.removeEventListener("online", online);
    window.removeEventListener("offline", offline);
  };
}
