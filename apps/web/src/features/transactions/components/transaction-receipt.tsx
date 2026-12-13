import { skipToken, useQuery } from "@tanstack/react-query";
import type { Overview } from "@trace/shared/overview";
import type { Transaction } from "@trace/shared/transactions";
import { CopyPlus, Pencil, Trash2 } from "lucide-react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { useShell } from "@/components/layout/shell-context";
import { Button } from "@/components/ui/button";
import { Spinner } from "@/components/ui/spinner";
import { useCanWrite } from "@/hooks/use-can-write";
import { useTransactionActions } from "@/hooks/use-transaction-actions";
import { accountsQuery } from "@/lib/accounts";
import { categoriesQuery } from "@/lib/categories";
import { FALLBACK_SETTINGS, settingsQuery } from "@/lib/settings";
import { accountInstitution } from "@/utils/account-picker";
import { useConfirmReview } from "../hooks/use-confirm-review";
import { categoryMonthText, dayIn, duplicatePreset, momentText, sourceText, wasEdited, whenText } from "../utils/transaction-view";
import { ReceiptAccounts } from "./receipt-accounts";
import { ReceiptDetails } from "./receipt-details";
import { ReceiptHero } from "./receipt-hero";

/**
 * A transaction read like a receipt (the detail's first view): the amount hero, the account(s) it touched, the
 * lines (category and its month so far, note, where it came from, review, reference) and the actions. Confirm leads
 * while a captured payment waits for review; otherwise Edit, which turns the detail into the form in place.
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
  const accounts = useQuery(accountsQuery).data ?? [];
  const categories = useQuery(categoriesQuery).data ?? [];
  // The Overview only if it is already in memory (its month by category): never a request of its own here.
  const overview = useQuery<Overview>({ queryKey: ["overview"], queryFn: skipToken }).data;
  const { remove } = useTransactionActions();
  const confirm = useConfirmReview();
  const { canWrite, reason } = useCanWrite("delete it");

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
  const edit = (
    <Button type="button" size="lg" variant={waiting ? "secondary" : "default"} className="flex-1" onClick={onEdit} data-receipt-edit>
      <Pencil /> Edit
    </Button>
  );
  const again = (big: boolean) => (
    <Button type="button" size={big ? "lg" : "sm"} variant={big ? "secondary" : "ghost"} className={big ? "flex-1" : undefined} onClick={addAgain}>
      <CopyPlus /> Add again
    </Button>
  );

  return (
    <div className="flex flex-col gap-5">
      <ReceiptHero transaction={t} category={category} when={whenText(t, today, zone)} />
      <ReceiptAccounts transaction={t} accounts={accountMap} />
      <ReceiptDetails
        transaction={t}
        categoryName={category?.name}
        categoryContext={categoryMonthText(overview, t, category?.name)}
        source={sourceText(t.source, bank ? accountInstitution(bank)?.short : null)}
        changed={wasEdited(t) ? momentText(t.updatedAt, today, zone) : null}
      />
      {sending ? <InlineMessage message="Your change is waiting for the connection. It saves when you're back online." /> : null}
      <div className="flex flex-col gap-2">
        <div className="flex flex-col gap-2 sm:flex-row">
          {waiting ? (
            <Button type="button" size="lg" className="flex-1" disabled={confirm.isPending} onClick={() => confirm.mutate(t)}>
              {confirm.isPending ? <Spinner /> : null}
              Confirm
            </Button>
          ) : null}
          {edit}
          {waiting ? null : again(true)}
        </div>
        <div className="flex flex-wrap items-center gap-2">
          {waiting ? again(false) : null}
          <Button
            type="button"
            size="sm"
            variant="ghost"
            className="ml-auto text-expense"
            // Deletes are never queued (states.md section 4): offline, the button says why it waits.
            disabled={!canWrite}
            title={reason}
            onClick={() => {
              remove.mutate(t);
              onDeleted();
            }}
          >
            <Trash2 /> Delete
          </Button>
        </div>
      </div>
    </div>
  );
}
