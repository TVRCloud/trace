import { useInfiniteQuery, useQuery, keepPreviousData } from "@tanstack/react-query";
import { useNavigate } from "@tanstack/react-router";
import { formatMoney } from "@trace/shared/money";
import { ArrowLeftRight, ReceiptText, Search } from "lucide-react";
import { useHideBalance } from "@/hooks/use-hide-balance";
import { useDebouncedValue } from "@/hooks/use-debounced-value";
import { useToday } from "@/hooks/use-today";
import { categoriesQuery } from "@/lib/categories";
import { transactionsQuery } from "@/lib/transactions";
import { LIVE_DELAY_MS, LIVE_LIMIT, canSearchLive, normalizeQuery, shortDate, signedAmount, transactionsSearch } from "@/utils/palette-search";
import { PaletteGroup, PaletteItem, PaletteNote } from "./palette-item";

const TYPE_NAME = { expense: "Spent", income: "Received", transfer: "Moved" } as const;

/**
 * The Search group: "Search transactions for ..." (opens the list with that text) and, from two characters, the first
 * few matching transactions from the API (debounced). Failure or waiting is one quiet row; it never breaks the palette.
 */
export function TransactionResults({ text, run }: { text: string; run: (action: () => void) => () => void }) {
  const navigate = useNavigate();
  const today = useToday();
  const { mask } = useHideBalance();
  const q = normalizeQuery(text);
  const settled = useDebouncedValue(q, LIVE_DELAY_MS);
  const live = canSearchLive(settled);
  const list = useInfiniteQuery({ ...transactionsQuery({ q: settled }, LIVE_LIMIT), enabled: live, placeholderData: keepPreviousData });
  const categories = useQuery(categoriesQuery).data;
  const names = new Map((categories ?? []).map((c) => [c.id, c.name]));
  const items = live ? (list.data?.pages[0]?.items ?? []).slice(0, LIVE_LIMIT) : [];
  const searching = canSearchLive(q) && (settled !== q || (list.isFetching && !list.isError));
  return (
    <PaletteGroup heading="Search">
      <PaletteItem id="search:transactions" icon={<Search />} label={`Search transactions for “${q}”`} onSelect={run(() => void navigate({ to: "/transactions", search: transactionsSearch(q) }))} />
      {items.map((t) => (
        <PaletteItem
          key={t.id}
          id={`transaction:${t.id}`}
          icon={t.type === "transfer" ? <ArrowLeftRight /> : <ReceiptText />}
          label={t.payee || t.note || (t.categoryId ? names.get(t.categoryId) : undefined) || TYPE_NAME[t.type]}
          hint={shortDate(t.localDate, today)}
          trailing={mask(signedAmount(t.type, t.amount, (p) => formatMoney(p)))}
          onSelect={run(() => void navigate({ to: "/transactions", search: { open: t.id } }))}
        />
      ))}
      {searching ? <PaletteNote>Searching…</PaletteNote> : null}
      {list.isError && live && !searching ? <PaletteNote>Couldn't search transactions</PaletteNote> : null}
    </PaletteGroup>
  );
}
