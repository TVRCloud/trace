import { useQuery } from "@tanstack/react-query";
import { NET_WORTH_RANGES, type NetWorthRange, addDays, localDate, netWorthSeries } from "@trace/shared/accounts";
import { netWorthQuery } from "../api/accounts-api";

/**
 * The hero's trend for a range: net worth per day, built back from today's
 * total with the daily changes the API returns (ADR 0024). "All" starts at
 * the first transaction, or 30 days back when there are none.
 */
export function useNetWorthTrend(total: number, range: NetWorthRange) {
  const today = localDate();
  const days = NET_WORTH_RANGES[range];
  const from = days === null ? null : addDays(today, -days);
  const query = useQuery(netWorthQuery(from));
  const deltas = query.data?.deltas ?? [];
  const first = query.data?.firstDate;
  const start = from ?? (first && first < addDays(today, -30) ? addDays(first, -1) : addDays(today, -30));
  const series = query.data ? netWorthSeries(total, deltas, start, today) : [];
  const values = series.map((p) => p.value);
  const change = values.length ? total - values[0]! : 0;
  return { values, change, start, loading: query.isPending, failed: query.isError };
}
