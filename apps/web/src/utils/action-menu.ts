/** What a ••• menu shows, in order: the entries with the separator in front of the first destructive item. */
export type MenuLine<T> = { kind: "item"; item: Exclude<T, { note: unknown }> } | { kind: "note"; text: unknown } | { kind: "separator" };

type Entry = { note: unknown } | { destructive?: boolean; [key: string]: unknown };

/** Lays out menu entries: a separator sets the first destructive item apart (never at the very top). */
export function layoutMenu<T extends Entry>(entries: T[]): MenuLine<T>[] {
  const firstDestructive = entries.findIndex((e) => !("note" in e) && e.destructive === true);
  const lines: MenuLine<T>[] = [];
  entries.forEach((e, i) => {
    if (i === firstDestructive && i > 0) lines.push({ kind: "separator" });
    lines.push("note" in e ? { kind: "note", text: e.note } : { kind: "item", item: e as Exclude<T, { note: unknown }> });
  });
  return lines;
}

/** Selecting an item: a disabled one stays focusable but does nothing and keeps the menu open. */
export function selectItem(item: { disabled?: boolean; onSelect: () => void }, event: { preventDefault: () => void }): void {
  if (item.disabled) return event.preventDefault();
  item.onSelect();
}

/** The reason line under a disabled item: only while it is disabled, and only when there is one. */
export function menuReason(item: { disabled?: boolean; reason?: string | null }): string | null {
  return item.disabled && item.reason ? item.reason : null;
}
