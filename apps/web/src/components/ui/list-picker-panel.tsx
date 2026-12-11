import { Check, Search } from "lucide-react";
import { type KeyboardEvent, type ReactNode, type RefObject, useEffect, useId, useState } from "react";
import { cn } from "@/lib/utils";
import { FIELD_FRAME } from "./field-frame";

export type PickerOption = {
  value: string;
  /** What a screen reader hears for the option. */
  label: string;
  content: ReactNode;
};
export type PickerGroup = { key: string; label?: string; options: PickerOption[] };

type Props = {
  label: string;
  groups: (query: string) => PickerGroup[];
  value: string;
  onPick: (value: string) => void;
  searchable: boolean;
  /** The element focused when the panel opens: the search box, or the list itself. */
  focusRef: RefObject<HTMLElement | null>;
  focusSearch: boolean;
  className?: string;
};

/**
 * The list inside a picker: an optional search box, then grouped options (the ARIA listbox pattern with
 * aria-activedescendant). Arrow keys, Home, End and Page keys move; Enter picks; Escape closes (the frame).
 */
export function ListPickerPanel({ label, groups, value, onPick, searchable, focusRef, focusSearch, className }: Props) {
  const base = useId();
  const [query, setQuery] = useState("");
  const shown = groups(query);
  const flat = shown.flatMap((g) => g.options);
  const [wanted, setActive] = useState(() => Math.max(0, flat.findIndex((o) => o.value === value)));
  // Clamped on every render: the list can shrink under it (a search, or the accounts changing while open).
  const active = Math.min(wanted, Math.max(0, flat.length - 1));
  const activeId = flat[active] ? `${base}-o-${active}` : undefined;
  // The result count, read out after a pause in typing, never on every key (states.md section 6).
  const [spoken, setSpoken] = useState("");
  useEffect(() => {
    if (!query) return setSpoken("");
    const t = setTimeout(() => setSpoken(flat.length ? `${flat.length} ${flat.length === 1 ? "result" : "results"}` : `No results for ${query}`), 500);
    return () => clearTimeout(t);
  }, [query, flat.length]);

  useEffect(() => {
    if (activeId) document.getElementById(activeId)?.scrollIntoView({ block: "nearest" });
  }, [activeId]);

  const onKeyDown = (e: KeyboardEvent) => {
    const last = flat.length - 1;
    const move: Record<string, number> = { ArrowDown: active + 1, ArrowUp: active - 1, Home: 0, End: last, PageDown: active + 8, PageUp: active - 8 };
    if (e.key in move) {
      // Home and End move the caret in the search box when there is text to move through.
      if (searchable && query && (e.key === "Home" || e.key === "End")) return;
      e.preventDefault();
      setActive(Math.min(last, Math.max(0, move[e.key]!)));
    } else if (e.key === "Enter") {
      e.preventDefault();
      const option = flat[active];
      if (option) onPick(option.value);
    }
  };

  let index = -1;
  return (
    <div className={cn("flex min-h-0 flex-col", className)}>
      {searchable ? (
        <div className="relative p-2 pb-1">
          <Search aria-hidden="true" className="pointer-events-none absolute top-1/2 left-5.5 size-4.5 -translate-y-1/2 text-ink2" />
          <input
            ref={(el) => {
              if (focusSearch) focusRef.current = el;
            }}
            type="search"
            role="combobox"
            aria-expanded="true"
            aria-controls={`${base}-list`}
            aria-autocomplete="list"
            aria-activedescendant={activeId}
            aria-label={`Search ${label.toLowerCase()}`}
            placeholder="Search"
            autoComplete="off"
            spellCheck={false}
            value={query}
            onChange={(e) => {
              setQuery(e.target.value);
              setActive(0);
            }}
            onKeyDown={onKeyDown}
            className={cn("h-11 w-full rounded-sm bg-card2 pr-3 pl-10 text-body text-ink placeholder:text-ink3", FIELD_FRAME)}
          />
        </div>
      ) : null}
      <div
        id={`${base}-list`}
        ref={(el) => {
          if (!focusSearch) focusRef.current = el;
        }}
        role="listbox"
        aria-label={label}
        aria-activedescendant={activeId}
        tabIndex={-1}
        onKeyDown={onKeyDown}
        className="min-h-0 flex-1 overflow-y-auto overscroll-contain p-1.5 outline-none"
      >
        {shown.map((g) => (
          <div key={g.key} role="group" aria-labelledby={g.label ? `${base}-g-${g.key}` : undefined} aria-label={g.label ? undefined : label}>
            {g.label ? (
              <div id={`${base}-g-${g.key}`} role="presentation" className="px-3 pt-3 pb-1 text-footnote font-semibold text-ink2">
                {g.label}
              </div>
            ) : null}
            {g.options.map((o) => {
              index += 1;
              const i = index;
              const selected = o.value === value;
              return (
                <div
                  key={o.value || "none"}
                  id={`${base}-o-${i}`}
                  role="option"
                  aria-selected={selected}
                  aria-label={o.label}
                  data-active={i === active || undefined}
                  onPointerMove={() => setActive(i)}
                  onClick={() => onPick(o.value)}
                  className="flex min-h-11 cursor-pointer items-center gap-3 rounded-sm px-3 py-2 text-ink data-active:bg-card2"
                >
                  <div className="min-w-0 flex-1">{o.content}</div>
                  <Check aria-hidden="true" className={cn("size-4.5 shrink-0 text-ink", selected ? "opacity-100" : "opacity-0")} />
                </div>
              );
            })}
          </div>
        ))}
        {flat.length === 0 ? <p className="px-3 py-6 text-center text-body-sm text-ink2">No results for “{query}”</p> : null}
      </div>
      <p role="status" className="sr-only">
        {spoken}
      </p>
    </div>
  );
}
