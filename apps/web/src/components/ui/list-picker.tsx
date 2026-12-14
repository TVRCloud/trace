import { ChevronDown } from "lucide-react";
import { Popover as PopoverPrimitive } from "radix-ui";
import { type ReactNode, useId, useRef, useState } from "react";
import { useMediaQuery } from "@/hooks/use-media-query";
import { cn } from "@/lib/utils";
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle, DialogTrigger } from "./dialog";
import { FIELD_FRAME } from "./field-frame";
import { ListPickerPanel, type PickerGroup } from "./list-picker-panel";

const triggers = {
  /** A form field: full width, the same outline and fill as Input. */
  field: "min-h-12 w-full rounded-md bg-card2 py-1.5 pr-11 pl-3 text-body",
  /** A filter pill above a list. */
  pill: "h-10 pointer-coarse:h-11 max-w-full rounded-full bg-card pr-9 pl-3 text-footnote font-semibold",
} as const;

type Props = {
  /** The trigger's id, for a `<label htmlFor>`. */
  id?: string;
  /** What is being chosen ("Account", "Bank"): the sheet's title and the list's name. */
  label: string;
  /** The id of the visible label, when there is one; otherwise `label` is read out with the value. */
  labelId?: string;
  groups: (query: string) => PickerGroup[];
  value: string;
  onChange: (value: string) => void;
  /** What the closed picker shows: the chosen option, drawn the same way as in the list. */
  display: ReactNode;
  /** What a screen reader hears for the chosen option, when the drawing alone would read badly ("•• 4321"). */
  spokenValue?: string;
  searchable?: boolean;
  variant?: keyof typeof triggers;
  invalid?: boolean;
  describedBy?: string;
  disabled?: boolean;
  className?: string;
};

/**
 * Choose one from a list with more to show than a native select can: grouped rows with icons and a second
 * line, and a search box for long lists. A popover under the trigger on wide windows; a bottom sheet on phones
 * (under 40 rem), as the app's own pickers are. The trigger is a button with the field outline.
 */
export function ListPicker({ id, label, labelId, groups, value, onChange, display, spokenValue, searchable = false, variant = "field", invalid, describedBy, disabled, className }: Props) {
  const wide = useMediaQuery("(min-width: 40rem)");
  const [open, setOpen] = useState(false);
  const focusRef = useRef<HTMLElement | null>(null);
  const base = useId();
  const pick = (next: string) => {
    onChange(next);
    setOpen(false);
  };

  const trigger = (
    <button
      id={id}
      type="button"
      disabled={disabled}
      aria-haspopup="listbox"
      aria-expanded={open}
      aria-labelledby={`${labelId ?? `${base}-label`} ${base}-value`}
      aria-invalid={invalid || undefined}
      aria-describedby={describedBy}
      className={cn("relative flex cursor-pointer items-center text-start text-ink disabled:cursor-not-allowed disabled:opacity-50", FIELD_FRAME, triggers[variant], className)}
    >
      {labelId ? null : (
        <span id={`${base}-label`} className="sr-only">
          {label}
        </span>
      )}
      {spokenValue ? (
        <span id={`${base}-value`} className="sr-only">
          {spokenValue}
        </span>
      ) : null}
      <span id={spokenValue ? undefined : `${base}-value`} aria-hidden={spokenValue ? true : undefined} className="flex min-w-0 flex-1 items-center">
        {display}
      </span>
      <ChevronDown aria-hidden="true" className={cn("pointer-events-none absolute top-1/2 size-4 -translate-y-1/2 text-ink2", variant === "pill" ? "end-3" : "end-3.5")} />
    </button>
  );

  const panel = (
    <ListPickerPanel
      label={label}
      groups={groups}
      value={value}
      onPick={pick}
      searchable={searchable}
      focusRef={focusRef}
      // On a phone the keyboard would cover the list, so the search box waits for a tap.
      focusSearch={searchable && wide}
      className={wide ? "max-h-[min(26rem,var(--radix-popover-content-available-height))]" : "max-h-[70dvh]"}
    />
  );

  if (wide) {
    return (
      // Modal, so the list scrolls inside a dialog too (the dialog's scroll lock would swallow the wheel).
      <PopoverPrimitive.Root open={open} onOpenChange={setOpen} modal>
        <PopoverPrimitive.Trigger asChild>{trigger}</PopoverPrimitive.Trigger>
        <PopoverPrimitive.Portal>
          <PopoverPrimitive.Content
            align="start"
            sideOffset={6}
            collisionPadding={16}
            onOpenAutoFocus={(e) => {
              e.preventDefault();
              focusRef.current?.focus();
            }}
            className="z-50 flex w-(--radix-popover-trigger-width) min-w-72 max-w-[calc(100vw-2rem)] flex-col overflow-hidden rounded-lg bg-popover text-popover-foreground shadow-[0_0.5rem_2rem_rgb(0_0_0/0.16)] ring-1 ring-line outline-none data-open:animate-in data-open:fade-in-0 data-open:zoom-in-95 data-closed:animate-out data-closed:fade-out-0 data-closed:zoom-out-95 motion-reduce:animate-none"
          >
            {panel}
          </PopoverPrimitive.Content>
        </PopoverPrimitive.Portal>
      </PopoverPrimitive.Root>
    );
  }

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>{trigger}</DialogTrigger>
      {open ? (
        <DialogContent
          onOpenAutoFocus={(e) => {
            e.preventDefault();
            focusRef.current?.focus();
          }}
          className="top-auto bottom-0 flex max-h-[92dvh] w-full max-w-full translate-y-0 flex-col gap-2 rounded-b-none px-2 pt-4 pb-[max(1rem,env(safe-area-inset-bottom))] sm:max-w-full"
        >
          <DialogHeader className="px-3">
            <DialogTitle className="text-headline">{label}</DialogTitle>
            <DialogDescription className="sr-only">Choose one</DialogDescription>
          </DialogHeader>
          {panel}
        </DialogContent>
      ) : null}
    </Dialog>
  );
}
