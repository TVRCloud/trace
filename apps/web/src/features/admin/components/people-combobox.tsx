import { Command } from "cmdk";
import { Check, LoaderCircle, X } from "lucide-react";
import { useId, useRef, useState } from "react";
import { UserAvatar } from "@/components/brand/user-avatar";
import { Button } from "@/components/ui/button";
import { CommandItem, CommandList } from "@/components/ui/command";
import { cn } from "@/lib/utils";
import { useComboboxIds } from "../hooks/use-combobox-ids";
import { usePeopleSearch } from "../hooks/use-people-search";
import { MAX_PEOPLE, type Person, peopleText } from "../utils/announcement";
import { enterMayPick } from "../utils/people-picker";
import { SEARCH_MAX } from "../utils/search-term";
import { PeoplePanelNote } from "./people-panel-note";

/**
 * Choose people for a message: a combobox over the users list (cmdk keeps the list, the highlight and the arrow keys).
 * Chosen people are chips with name and email, inside the same box as the search. Arrows move, Enter chooses (or
 * unchooses) and the list stays open for the next one, Backspace in an empty box removes the last chip, Esc closes.
 * Enter does nothing while a new search is still on its way, so it never picks a row from the previous term. The
 * search box is a plain input (`id` is yours, so a label can point at it) with the combobox ARIA set here; the list is
 * part of the page, not a floating layer, so a click or tap never steals focus or closes it.
 */
export function PeopleCombobox({
  id,
  people,
  onToggle,
  onRemove,
  onRemoveLast,
  onClear,
  error,
  onBlur,
}: {
  id: string;
  people: readonly Person[];
  onToggle: (person: Person) => void;
  onRemove: (id: string) => void;
  onRemoveLast: () => void;
  onClear: () => void;
  error?: string | undefined;
  onBlur: () => void;
}) {
  const [text, setText] = useState("");
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState("");
  const root = useRef<HTMLDivElement>(null);
  const input = useRef<HTMLInputElement>(null);
  const errorId = useId();
  const search = usePeopleSearch(text);
  const { listId, activeId } = useComboboxIds(root);
  const chosen = new Set(people.map((p) => p.id));
  const full = people.length >= MAX_PEOPLE;
  // The highlighted row stays put while results update; it only moves when its person is gone.
  const highlighted = search.users.some((u) => u.id === active) ? active : (search.users[0]?.id ?? "");

  // Keep a click or tap on the list, a chip or a button from taking focus off the search box.
  const keepFocus = (e: React.MouseEvent) => e.preventDefault();

  return (
    <div
      ref={root}
      className="relative"
      onBlur={(e) => {
        if (root.current?.contains(e.relatedTarget as Node | null)) return;
        setOpen(false);
        onBlur();
      }}
    >
      <Command shouldFilter={false} loop value={highlighted} onValueChange={setActive} className="overflow-visible bg-transparent" label="Search results">
        {/* The box: chips then the search, wrapping like text. Clicking anywhere in it focuses the search. */}
        <div
          data-invalid={error ? "true" : undefined}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) {
              e.preventDefault();
              input.current?.focus();
            }
          }}
          className="flex max-h-[min(14rem,40vh)] min-h-12 cursor-text flex-wrap items-center gap-1.5 overflow-y-auto rounded-md border border-field bg-card2 px-2.5 py-1.5 transition-[border-color,box-shadow] duration-150 focus-within:border-field-focus focus-within:ring-1 focus-within:ring-field-focus data-[invalid=true]:border-field-error data-[invalid=true]:focus-within:ring-field-error"
        >
          <ul aria-label="Chosen people" className="contents">
            {people.map((p) => (
              <li key={p.id} onMouseDown={keepFocus} className="flex min-h-9 max-w-full items-center gap-1 rounded-full bg-card py-0.5 pr-1 pl-3 ring-1 ring-line2">
                <span className="min-w-0 truncate text-footnote">
                  {p.name}
                  <span className="ml-1.5 text-ink2">{p.email}</span>
                </span>
                <button
                  type="button"
                  onClick={() => {
                    onRemove(p.id);
                    input.current?.focus();
                  }}
                  aria-label={`Remove ${p.name}`}
                  className="grid size-8 shrink-0 place-items-center rounded-full text-ink2 outline-none hover:bg-card2 focus-visible:ring-3 focus-visible:ring-ring/40"
                >
                  <X className="size-4" aria-hidden="true" />
                </button>
              </li>
            ))}
          </ul>
          <input
            ref={input}
            id={id}
            type="text"
            role="combobox"
            aria-expanded={open}
            aria-haspopup="listbox"
            aria-autocomplete="list"
            aria-controls={listId}
            aria-activedescendant={open ? activeId : undefined}
            aria-invalid={error ? true : undefined}
            aria-describedby={error ? errorId : undefined}
            value={text}
            maxLength={SEARCH_MAX}
            onChange={(e) => {
              setText(e.target.value);
              setOpen(true);
            }}
            onFocus={() => setOpen(true)}
            onClick={() => setOpen(true)}
            onKeyDown={(e) => {
              if (e.key === "Backspace" && text === "" && people.length > 0) {
                e.preventDefault();
                onRemoveLast();
              } else if (e.key === "Escape" && open) {
                // Closes the list only: a dialog or sheet around this form stays open.
                e.preventDefault();
                e.stopPropagation();
                setOpen(false);
              } else if (e.key === "Enter" && !enterMayPick({ open, ready: search.ready, searching: search.searching })) {
                // Not yet: the rows on screen may belong to an earlier term, and Enter must never send the form.
                e.preventDefault();
                e.stopPropagation();
                setOpen(true);
              } else if (!open && (e.key === "ArrowDown" || e.key === "ArrowUp")) {
                setOpen(true);
              }
            }}
            placeholder={people.length === 0 ? "Search by name or email" : "Add another person"}
            autoComplete="off"
            enterKeyHint="done"
            className="h-9 min-w-[min(12rem,100%)] flex-1 bg-transparent text-body outline-none placeholder:text-ink3"
          />
          {search.searching ? <LoaderCircle className="size-4 shrink-0 animate-spin text-ink3 motion-reduce:animate-none" aria-hidden="true" /> : null}
        </div>

        {/* Always in the page (the search box points at it) and hidden while closed. */}
        <div hidden={!open} onMouseDown={keepFocus} className={cn("absolute inset-x-0 top-full z-30 mt-1.5 overflow-hidden rounded-lg bg-card shadow-lg ring-1 ring-line", !open && "hidden")}>
          <CommandList>
            {search.users.map((u) => {
              const isChosen = chosen.has(u.id);
              return (
                <CommandItem key={u.id} value={u.id} disabled={full && !isChosen} onSelect={() => onToggle({ id: u.id, name: u.name, email: u.email })} aria-label={`${u.name}, ${u.email}${isChosen ? ", chosen" : ""}`}>
                  <UserAvatar name={u.name} />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-body-sm">{u.name}</span>
                    <span className="block truncate text-footnote text-ink2">{u.email}</span>
                  </span>
                  {isChosen ? (
                    <span className="flex shrink-0 items-center gap-1 text-footnote font-semibold text-ink">
                      <Check className="size-4" aria-hidden="true" /> Chosen
                    </span>
                  ) : null}
                </CommandItem>
              );
            })}
          </CommandList>
          <PeoplePanelNote search={search} full={full} />
        </div>
      </Command>
      <div className="mt-2 flex flex-wrap items-center justify-between gap-x-3 text-footnote text-ink2">
        <p aria-live="polite">
          {peopleText(people.length)} chosen
          {people.length >= MAX_PEOPLE ? `, the most you can send to at once (${MAX_PEOPLE})` : ` (up to ${MAX_PEOPLE})`}
        </p>
        {people.length > 1 ? (
          <Button
            type="button"
            variant="ghost"
            size="sm"
            className="-mr-3 text-ink2"
            onClick={() => {
              onClear();
              input.current?.focus();
            }}
          >
            Clear all
          </Button>
        ) : null}
      </div>
      {error ? (
        <p id={errorId} role="alert" className="mt-1 text-footnote text-destructive">
          {error}
        </p>
      ) : null}
    </div>
  );
}
