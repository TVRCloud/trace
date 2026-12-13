import { type RefObject, useEffect, useState } from "react";

/**
 * The ids cmdk gives its list and its highlighted row, read back from the DOM so the search box can point at them
 * (`aria-controls`, `aria-activedescendant`). cmdk makes the ids itself and doesn't let a caller set them.
 */
export function useComboboxIds(root: RefObject<HTMLElement | null>): { listId: string | undefined; activeId: string | undefined } {
  const [ids, setIds] = useState<{ listId: string | undefined; activeId: string | undefined }>({ listId: undefined, activeId: undefined });
  // After every render; the state only changes when an id did, so this settles at once.
  useEffect(() => {
    const el = root.current;
    if (!el) return;
    const listId = el.querySelector("[cmdk-list]")?.id || undefined;
    const activeId = el.querySelector('[cmdk-item][data-selected="true"]')?.id || undefined;
    setIds((prev) => (prev.listId === listId && prev.activeId === activeId ? prev : { listId, activeId }));
  });
  return ids;
}
