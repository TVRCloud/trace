import { Ellipsis, type LucideIcon } from "lucide-react";
import { type ReactNode, useId } from "react";
import { Button } from "@/components/ui/button";
import { layoutMenu, menuReason, selectItem } from "@/utils/action-menu";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuTrigger } from "@/components/ui/dropdown-menu";

/** A menu action. `destructive` draws it in the expense colour under a separator; a disabled one says why in `reason`. */
export type ActionMenuItem = {
  icon: LucideIcon;
  label: ReactNode;
  onSelect: () => void;
  destructive?: boolean;
  disabled?: boolean;
  reason?: string | null;
  /** For tests and QA hooks. */
  testId?: string;
};

/** A line of context that does nothing ("Changed 2 days ago"). */
export type ActionMenuNote = { note: ReactNode };

export type ActionMenuEntry = ActionMenuItem | ActionMenuNote;

function Row({ item }: { item: ActionMenuItem }) {
  const reasonId = useId();
  const Icon = item.icon;
  const why = menuReason(item);
  return (
    <>
      <DropdownMenuItem
        variant={item.destructive ? "destructive" : "default"}
        aria-disabled={item.disabled || undefined}
        className={item.disabled ? "opacity-50" : undefined}
        aria-describedby={why ? reasonId : undefined}
        data-testid={item.testId}
        onSelect={(e) => selectItem(item, e)}
      >
        <Icon /> {item.label}
      </DropdownMenuItem>
      {why ? (
        <p id={reasonId} className="px-3 pb-2 text-footnote text-ink2">
          {why}
        </p>
      ) : null}
    </>
  );
}

/**
 * The one ••• menu: a 44 px trigger and a list of actions on the shared dropdown primitive (rows 44 high, 18 px
 * icons, tokens only). A destructive item sits under a separator, a disabled one carries its reason. `label` names
 * the trigger for screen readers ("More for Cash"). Pass `trigger` to open it from something else.
 */
export function ActionMenu({
  label,
  items,
  align = "end",
  variant = "ghost",
  trigger,
  className,
  triggerProps,
}: {
  label: string;
  items: ActionMenuEntry[];
  align?: "start" | "center" | "end";
  variant?: "ghost" | "secondary";
  trigger?: ReactNode;
  className?: string;
  /** Extra attributes for the default trigger (a focus hook, a test id). */
  triggerProps?: Record<`data-${string}`, string | boolean>;
}) {
  const lines = layoutMenu(items);
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        {trigger ?? (
          <Button type="button" variant={variant} size="icon" aria-label={label} className={className ?? "shrink-0 text-ink2"} {...triggerProps}>
            <Ellipsis />
          </Button>
        )}
      </DropdownMenuTrigger>
      <DropdownMenuContent align={align} aria-label={label}>
        {lines.map((line, i) =>
          line.kind === "separator" ? (
            <DropdownMenuSeparator key={i} />
          ) : line.kind === "note" ? (
            <p key={i} className="px-3 py-2 text-footnote text-ink2">
              {line.text as ReactNode}
            </p>
          ) : (
            <Row key={i} item={line.item} />
          ),
        )}
      </DropdownMenuContent>
    </DropdownMenu>
  );
}
