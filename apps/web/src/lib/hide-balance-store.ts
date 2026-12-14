// "Hide balance": one switch on Home that masks every figure on the page. It lasts on this device (localStorage), so
// a page opened in public stays hidden until you show it. Plain module state, read by React through hooks/use-hide-balance.ts.

const KEY = "trace-hide-balance";
const listeners = new Set<() => void>();

function stored(): boolean {
  try {
    return localStorage.getItem(KEY) === "1";
  } catch {
    return false;
  }
}

let hidden = typeof window === "undefined" ? false : stored();

export function getHidden(): boolean {
  return hidden;
}

export function setHidden(next: boolean) {
  hidden = next;
  try {
    if (next) localStorage.setItem(KEY, "1");
    else localStorage.removeItem(KEY);
  } catch {
    // Private mode or blocked storage: the choice lasts for this page only.
  }
  listeners.forEach((l) => l());
}

export function subscribeHidden(listener: () => void): () => void {
  listeners.add(listener);
  return () => listeners.delete(listener);
}
