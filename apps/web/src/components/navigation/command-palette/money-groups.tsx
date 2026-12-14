import { useQuery } from "@tanstack/react-query";
import { useNavigate } from "@tanstack/react-router";
import { formatMoney } from "@trace/shared/money";
import { repeatLabel } from "@trace/shared/recurring";
import { Building2, CalendarClock, CreditCard, Tags } from "lucide-react";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { recurringQuery } from "@/lib/recurring";
import { filterByName } from "@/utils/palette-search";
import { PaletteGroup, PaletteItem } from "./palette-item";

const LIMIT = 4;

/**
 * The person's own accounts (cards too), categories and bills that match the text, from the cached lists. Balances and
 * amounts are masked while balances are hidden. Rendered only while there is text, so an empty palette asks for nothing.
 */
export function MoneyGroups({ text, run }: { text: string; run: (action: () => void) => () => void }) {
  const navigate = useNavigate();
  const { mask } = useHideBalance();
  const accounts = useQuery(accountsQuery).data;
  const categories = useQuery(categoriesQuery).data;
  const bills = useQuery(recurringQuery).data;
  const accountRows = filterByName((accounts ?? []).filter((a) => !a.archivedAt), text, LIMIT, (a) => [a.name]);
  const categoryRows = filterByName((categories ?? []).filter((c) => !c.archivedAt), text, LIMIT, (c) => [c.name]);
  const categoryName = new Map((categories ?? []).map((c) => [c.id, c.name]));
  const billRows = filterByName(bills ?? [], text, LIMIT, (b) => [b.payee ?? undefined, b.note ?? undefined, b.categoryId ? categoryName.get(b.categoryId) : undefined]);
  return (
    <>
      {accountRows.length > 0 ? (
        <PaletteGroup heading="Your accounts">
          {accountRows.map((a) => (
            <PaletteItem
              key={a.id}
              id={`account:${a.id}`}
              icon={a.type === "credit_card" ? <CreditCard /> : <Building2 />}
              label={a.name}
              trailing={mask(formatMoney(a.balance))}
              onSelect={run(() => void navigate({ to: "/accounts/$accountId", params: { accountId: a.id } }))}
            />
          ))}
        </PaletteGroup>
      ) : null}
      {categoryRows.length > 0 ? (
        <PaletteGroup heading="Your categories">
          {categoryRows.map((c) => (
            <PaletteItem key={c.id} id={`category:${c.id}`} icon={<Tags />} label={c.name} hint="Show its transactions" onSelect={run(() => void navigate({ to: "/transactions", search: { categoryId: c.id } }))} />
          ))}
        </PaletteGroup>
      ) : null}
      {billRows.length > 0 ? (
        <PaletteGroup heading="Your bills">
          {billRows.map((b) => (
            <PaletteItem
              key={b.id}
              id={`bill:${b.id}`}
              icon={<CalendarClock />}
              label={b.payee || b.note || (b.categoryId ? categoryName.get(b.categoryId) : undefined) || "Bill"}
              hint={repeatLabel(b.every, b.unit)}
              trailing={mask(formatMoney(b.amount))}
              onSelect={run(() => void navigate({ to: "/recurring" }))}
            />
          ))}
        </PaletteGroup>
      ) : null}
    </>
  );
}
