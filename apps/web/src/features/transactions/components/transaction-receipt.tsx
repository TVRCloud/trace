import { skipToken, useQuery } from "@tanstack/react-query";
import type { Overview } from "@trace/shared/overview";
import type { Transaction } from "@trace/shared/transactions";
import { CopyPlus } from "lucide-react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { useTransactionActions } from "@/hooks/use-transaction-actions";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { FALLBACK_SETTINGS, settingsQuery } from "@/lib/settings";
import { accountInstitution } from "@/utils/account-picker";
import { useConfirmReview } from "../hooks/use-confirm-review";
import { accountsLoad } from "../utils/account-load";
import { categoryMonthText, dayIn, duplicatePreset, momentText, wasEdited, whenText } from "../utils/transaction-view";
import { ReceiptDetails } from "./receipt-details";
import { ReceiptHero } from "./receipt-hero";
import { ReceiptMenu } from "./receipt-menu";

/**
 * A transaction read like a receipt (the detail's first view): a small centred hero, one grouped list (category,
 * account(s), note, source) and, top right, Add again and the ••• menu (Edit all details, Copy reference, Delete).
 * Confirm shows only while a captured payment waits for review. Edit turns the detail into the form in place.
 */
export function TransactionReceipt({
  transaction: t,
  sending,
  onEdit,
  onDeleted,
}: {
  transaction: Transaction;
  /** An edit of this row waits for the connection (issue #56). */
  sending: boolean;
  onEdit: () => void;
  onDeleted: () => void;
}) {
  const { openNewEntry } = useShell();
  const settings = useQuery(settingsQuery).data ?? FALLBACK_SETTINGS;
  const accountsQ = useQuery(accountsQuery);
  const accounts = accountsQ.data ?? [];
  const categories = useQuery(categoriesQuery).data ?? [];
  // The Overview only if it is already in memory (its month by category): never a request of its own here.
  const overview = useQuery<Overview>({ queryKey: ["overview"], queryFn: skipToken }).data;
  const { remove } = useTransactionActions();
  const confirm = useConfirmReview();

  const zone = settings.timezone;
  const today = dayIn(Date.now(), zone);
  const accountMap = new Map(accounts.map((a) => [a.id, a]));
  const category = categories.find((c) => c.id === t.categoryId);
  const bank = accountMap.get(t.accountId);
  const waiting = t.reviewStatus === "unreviewed";

  const addAgain = () =>
    openNewEntry(
      duplicatePreset(t, {
        accountIds: new Set(accounts.filter((a) => a.archivedAt === null).map((a) => a.id)),
        categoryIds: new Set(categories.filter((c) => c.archivedAt === null).map((c) => c.id)),
      }),
    );
  const monthSoFar = categoryMonthText(overview, t, category?.name);

  return (
    <div className="flex flex-col gap-5">
      <div className="-mt-1 flex justify-end gap-2">
        <Button type="button" variant="secondary" size="icon-sm" className="rounded-full" aria-label="Add again" title="Add again" onClick={addAgain}>
          <CopyPlus />
        </Button>
        <ReceiptMenu
          transaction={t}
          changed={wasEdited(t) ? momentText(t.updatedAt, today, zone) : null}
          onEdit={onEdit}
          onDelete={() => {
            remove.mutate(t);
            onDeleted();
          }}
        />
      </div>
      <ReceiptHero transaction={t} category={category} when={whenText(t, today, zone)} waiting={waiting} />
      <div className="flex flex-col gap-2">
        <ReceiptDetails transaction={t} category={category} accounts={accountMap} accountsLoad={accountsLoad(accountsQ)} source={bank ? (accountInstitution(bank)?.short ?? null) : null} onEdit={onEdit} />
        {monthSoFar ? <p className="px-4 text-footnote text-ink2">{monthSoFar}</p> : null}
      </div>
      {sending ? <InlineMessage message="Your change is waiting for the connection. It saves when you're back online." /> : null}
      {waiting ? (
        <Button type="button" size="lg" disabled={confirm.isPending} onClick={() => confirm.mutate(t)}>
          {confirm.isPending ? <Spinner /> : null}
          Confirm
        </Button>
      ) : null}
    </div>
  );
}
