import { Layers } from "lucide-react";
import { cn } from "@/lib/utils";
import { ListPicker } from "@/components/ui/list-picker";
import type { PickerGroup } from "@/components/ui/list-picker-panel";
import { PICKER_SEARCH_FROM, type PickerAccount, accountSpokenLabel, groupAccounts } from "@/utils/account-picker";
import { AccountIdentity } from "./account-identity";

type Props<A extends PickerAccount> = {
  id?: string;
  /** "Account", "From", "To": the sheet's title and what the trigger is called. */
  label: string;
  /** The id of a visible label above the picker. */
  labelId?: string;
  /** Every account the person has; archived ones are hidden from the list (a chosen one still shows). */
  accounts: readonly A[];
  value: string;
  onChange: (id: string) => void;
  /** A first row that clears the choice, for filters: "All accounts". */
  anyLabel?: string;
  /** Leave these out of the list (the From account in a To picker). */
  exclude?: string;
  variant?: "field" | "pill";
  invalid?: boolean;
  describedBy?: string;
  /** For the trigger: a fill that differs from its surface (bg-card on a card2 box). */
  className?: string;
};

/**
 * The one account picker (new entry, transfer, recurring, review, filters): rows grouped by type, each with
 * its icon in the account's colour, name, bank and last 4 digits, and balance. A search box appears past six
 * accounts. On phones it opens as a bottom sheet.
 */
export function AccountPicker<A extends PickerAccount>({ id, label, labelId, accounts, value, onChange, anyLabel, exclude, variant = "field", invalid, describedBy, className }: Props<A>) {
  const chosen = accounts.find((a) => a.id === value);
  const listed = accounts.filter((a) => a.id !== exclude);
  const live = listed.filter((a) => a.archivedAt === null);
  const pill = variant === "pill";

  const groups = (query: string): PickerGroup[] => {
    const any: PickerGroup[] = anyLabel
      ? [{ key: "any", options: [{ value: "", label: anyLabel, content: anyRow(anyLabel) }] }]
      : [];
    return [
      ...any,
      ...groupAccounts(listed, query).map((g) => ({
        key: g.key,
        label: g.label,
        options: g.accounts.map((a) => ({ value: a.id, label: accountSpokenLabel(a), content: <AccountIdentity account={a} /> })),
      })),
    ];
  };

  const display = chosen ? (
    <AccountIdentity account={chosen} balance={!pill} compact={pill} />
  ) : anyLabel ? (
    <span className="truncate">{anyLabel}</span>
  ) : (
    <span className="truncate text-ink3">Choose account</span>
  );

  return (
    <ListPicker
      id={id}
      label={label}
      labelId={labelId}
      groups={groups}
      value={value}
      onChange={onChange}
      display={display}
      spokenValue={chosen ? accountSpokenLabel(chosen) : (anyLabel ?? "None chosen")}
      searchable={live.length >= PICKER_SEARCH_FROM}
      variant={variant}
      invalid={invalid}
      describedBy={describedBy}
      className={pill ? className : cn("min-h-14", className)}
    />
  );
}

/** The "All accounts" row: a neutral icon where an account's colour would be. */
const anyRow = (label: string) => (
  <span className="flex items-center gap-3">
    <span aria-hidden="true" className="grid size-8 shrink-0 place-items-center rounded-full bg-card2 text-ink2">
      <Layers className="size-4" />
    </span>
    <span className="text-body text-ink">{label}</span>
  </span>
);
