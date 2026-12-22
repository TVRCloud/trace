import { useQuery } from "@tanstack/react-query";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { planQuery } from "@/lib/money-plan";
import { overviewQuery } from "@/lib/overview";
import { useToday } from "@/hooks/use-today";

/**
 * Everything Home's page frame reads, in one place: the overview (which carries the accounts), the accounts list as a fallback
 * for an answer without them, the categories, and the month's plan, which waits for the overview's day so the first paint is
 * not two requests deep. The panels read their own extras (trends, transactions) and run in parallel.
 */
export function useHomeQueries() {
  const overview = useQuery(overviewQuery);
  const deviceToday = useToday();
  const o = overview.data;
  const inline = o?.accounts;
  const accounts = useQuery({ ...accountsQuery, enabled: !inline && !overview.isPending });
  const categories = useQuery(categoriesQuery);
  const today = o?.today ?? deviceToday;
  const plan = useQuery({ ...planQuery(today.slice(0, 7)), enabled: Boolean(o) });
  return { overview, accounts, categories, plan, today, accountList: inline ?? accounts.data };
}
