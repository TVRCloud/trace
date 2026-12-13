import { keepPreviousData, useQuery } from "@tanstack/react-query";
import { addDays } from "@trace/shared/accounts";
import { NET_WORTH_RANGES, type NetWorthRange, netWorthSeries } from "@trace/shared/net-worth";
import { useToday } from "@/hooks/use-today";
import { netWorthQuery } from "../api/accounts-api";

/**
 * The hero's trend for a range: net worth per day, built back from today's
 * total with the daily changes the API returns (ADR 0024). "All" starts at
 * the first transaction, or 30 days back when there are none.
 */
export function useNetWorthTrend(total: number, range: NetWorthRange) {
  const today = useToday();
  const days = NET_WORTH_RANGES[range];
  const from = days === null ? null : addDays(today, -days);
  // The last range stays on screen while the next one loads (no jump back to a skeleton).
  const query = useQuery({ ...netWorthQuery(from), placeholderData: keepPreviousData });
  const deltas = query.data?.deltas ?? [];
  const first = query.data?.firstDate;
  const start = from ?? (first && first < addDays(today, -30) ? addDays(first, -1) : addDays(today, -30));
  const series = query.data ? netWorthSeries(total, deltas, start, today) : [];
  const values = series.map((p) => p.value);
  const change = values.length ? total - values[0]! : 0;
  return {
    values,
    change,
    start,
    loading: query.isPending,
    /** Failed with nothing to show: no trend, never a made-up flat line. */
    failed: query.isError && !query.data,
    error: query.error,
    retrying: query.isFetching,
    retry: () => void query.refetch(),
  };
}
