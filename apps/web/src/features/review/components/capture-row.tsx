import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { type Capture, REASON_TEXT } from "@trace/shared/captures";
import { type Category, pickable } from "@trace/shared/categories";
import { newId } from "@trace/shared/id";
import { formatMoney, parseAmount } from "@trace/shared/money";
import { Check, Trash2 } from "lucide-react";
import { useRef, useState } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import { accountsQuery } from "@/lib/accounts";
import { describeError } from "@/lib/api-error";
import { useReviewActions } from "../hooks/use-review-actions";
import { SourceLine } from "./source-line";

/** A message Trace could not turn into a payment: pick the account and category (and the amount, if none was read), or discard it. */
export function CaptureRow({ capture: c, categories }: { capture: Capture; categories: Category[] }) {
  const accountsQ = useQuery(accountsQuery);
  const live = (accountsQ.data ?? []).filter((a) => a.archivedAt === null);
  const [type, setType] = useState<"expense" | "income">(c.type ?? "expense");
  const [amountText, setAmountText] = useState("");
  const [accountId, setAccountId] = useState(c.accountId ?? "");
  const [categoryId, setCategoryId] = useState("");
  const [error, setError] = useState<string>();
  const { resolve, discard } = useReviewActions();
  // One id for this payment across retries: a lost answer then a second tap returns the same payment.
  const transactionId = useRef(newId());
  const known = c.amount !== null && c.type !== null;
  const options = pickable(categories, type);
  const chosenAccount = accountId || live[0]?.id || "";
  const chosenCategory = options.some((x) => x.id === categoryId) ? categoryId : (options[0]?.id ?? "");

  const create = () => {
    const amount = known ? c.amount : parseAmount(amountText);
    if (!amount) return setError("Enter the amount, like 250 or 250.50.");
    if (!chosenAccount) return setError("Add an account first, then come back to add this payment.");
    setError(undefined);
    resolve.mutate(
      { id: c.id, input: { transactionId: transactionId.current, accountId: chosenAccount, categoryId: chosenCategory, type, amount, payee: c.merchant, rememberDigits: true } },
      { onError: (e) => setError(describeError(e, "add the payment")) },
    );
  };

  return (
    <li className="flex flex-col gap-4 rounded-xl bg-card p-4 ring-1 ring-line2 sm:p-5">
      <div className="flex items-start gap-3">
        <div className="min-w-0 flex-1">
          <p className="truncate text-headline">{c.merchant || c.bankName || c.sender || "Bank message"}</p>
          <p className="text-footnote text-ink2">{c.reason ? REASON_TEXT[c.reason] : "Waiting"}</p>
          <SourceLine capture={c} />
        </div>
        {known ? (
          <p className="tabular text-headline">
            {c.type === "income" ? "+" : "−"}
            {formatMoney(c.amount!, { currency: c.currency ?? undefined })}
          </p>
        ) : (
          <p className="text-footnote text-ink3">No amount read</p>
        )}
      </div>
      {live.length === 0 && !accountsQ.isPending ? (
        <InlineMessage warn message="You have no accounts yet, so this payment has nowhere to go." />
      ) : (
        <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
          {!known ? (
            <>
              <div className="flex flex-col gap-1.5">
                <label htmlFor={`type-${c.id}`} className="text-footnote text-ink2">
                  Type
                </label>
                <NativeSelect id={`type-${c.id}`} value={type} onChange={(e) => setType(e.target.value as "expense" | "income")}>
                  <option value="expense">Spent</option>
                  <option value="income">Received</option>
                </NativeSelect>
              </div>
              <div className="flex flex-col gap-1.5">
                <label htmlFor={`amount-${c.id}`} className="text-footnote text-ink2">
                  Amount
                </label>
                <Input id={`amount-${c.id}`} inputMode="decimal" placeholder="250" value={amountText} onChange={(e) => setAmountText(e.target.value.replace(/[^\d.]/g, ""))} className="tabular" />
              </div>
            </>
          ) : null}
          <div className="flex flex-col gap-1.5">
            <label htmlFor={`account-${c.id}`} className="text-footnote text-ink2">
              Account
            </label>
            <NativeSelect id={`account-${c.id}`} value={chosenAccount} onChange={(e) => setAccountId(e.target.value)}>
              {live.map((a) => (
                <option key={a.id} value={a.id}>
                  {a.name}
                </option>
              ))}
            </NativeSelect>
          </div>
          <div className="flex flex-col gap-1.5">
            <label htmlFor={`category-${c.id}`} className="text-footnote text-ink2">
              Category
            </label>
            <NativeSelect id={`category-${c.id}`} value={chosenCategory} onChange={(e) => setCategoryId(e.target.value)}>
              {options.map((x) => (
                <option key={x.id} value={x.id}>
                  {x.name}
                </option>
              ))}
            </NativeSelect>
          </div>
        </div>
      )}
      <InlineMessage warn message={error} />
      <div className="flex flex-wrap gap-2">
        {live.length === 0 && !accountsQ.isPending ? (
          <Button asChild>
            <Link to="/accounts">Add an account</Link>
          </Button>
        ) : (
          <Button onClick={create} disabled={resolve.isPending}>
            <Check /> Add payment
          </Button>
        )}
        <Button variant="ghost" onClick={() => discard.mutate(c.id)} disabled={discard.isPending}>
          <Trash2 /> Discard
        </Button>
      </div>
    </li>
  );
}
