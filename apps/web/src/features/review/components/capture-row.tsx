import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { type Capture, REASON_TEXT } from "@trace/shared/captures";
import { type Category, pickable } from "@trace/shared/categories";
import { newId } from "@trace/shared/id";
import { parseAmount } from "@trace/shared/money";
import { signedAmount } from "@trace/shared/money-display";
import { Check, MessageSquareText, Trash2 } from "lucide-react";
import { useRef, useState } from "react";
import { InlineMessage } from "@/components/feedback/inline-message";
import { AccountPicker } from "@/components/pickers/account-picker";
import { ListRow } from "@/components/layout/list-row";
import { RowIcon } from "@/components/layout/row-icon";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import { accountsQuery } from "@/lib/accounts";
import { ApiError, describeError } from "@/lib/api-error";
import { useReviewActions } from "../hooks/use-review-actions";
import { type ResolveErrors, billCard, billFromAccount, resolveErrors } from "../utils/resolve-errors";
import { FieldMessage } from "./field-message";
import { SourceLine } from "./source-line";

type Kind = "bill" | "expense" | "income";

const KIND_LABELS: Record<Kind, string> = { bill: "Paid my card bill", expense: "Spent", income: "Received" };

/**
 * A message Trace could not turn into a payment: pick the account and category (and the amount, if none was read),
 * or discard it. A card bill payment (reason card_payment) can also be saved as what it is, "Paid my card bill": a
 * transfer from a bank account to the card, the card preselected from the message's digits.
 */
export function CaptureRow({ capture: c, categories }: { capture: Capture; categories: Category[] }) {
  const accountsQ = useQuery(accountsQuery);
  const live = (accountsQ.data ?? []).filter((a) => a.archivedAt === null);
  const cards = live.filter((a) => a.type === "credit_card");
  const isBill = c.reason === "card_payment";
  const [kind, setKind] = useState<Kind>(isBill ? "bill" : (c.type ?? "expense"));
  const [amountText, setAmountText] = useState("");
  const [accountId, setAccountId] = useState("");
  const [toAccountId, setToAccountId] = useState("");
  const [categoryId, setCategoryId] = useState("");
  const [errors, setErrors] = useState<ResolveErrors>({});
  const { resolve, discard } = useReviewActions();
  // One id for this payment across retries: a lost answer then a second tap returns the same payment.
  const transactionId = useRef(newId());
  const known = c.amount !== null && c.type !== null;
  const bill = kind === "bill";
  const type = bill ? "expense" : kind;
  const options = pickable(categories, type);
  // The card a bill went to: the one the message's digits point at, else the first card.
  const suggested = c.suggestedToAccountId ?? null;
  const chosenCard = billCard(cards, suggested, toAccountId);
  const payers = live.filter((a) => a.type !== "credit_card");
  const pickedPayer = payers.some((a) => a.id === accountId) ? accountId : "";
  const chosenAccount = bill ? pickedPayer || billFromAccount(live, c.accountId) : accountId || c.accountId || live[0]?.id || "";
  const chosenCategory = options.some((x) => x.id === categoryId) ? categoryId : (options[0]?.id ?? "");
  const id = (field: string) => `${field}-${c.id}`;
  const clear = (field: keyof ResolveErrors) => setErrors((e) => ({ ...e, [field]: undefined, form: undefined }));

  const create = () => {
    const amount = known ? c.amount : parseAmount(amountText);
    if (!amount) return setErrors({ amount: "Enter the amount, like 250 or 250.50." });
    if (!chosenAccount) {
      return setErrors(bill ? { accountId: "Add a bank account to pay the bill from." } : { form: "Add an account first, then come back to add this payment." });
    }
    if (bill && !chosenCard) return setErrors({ toAccountId: "Pick the card this bill paid." });
    setErrors({});
    // A bill only ever goes to a suggested or picked card (billCard), so saving the message's digits on it is safe.
    const common = { transactionId: transactionId.current, accountId: chosenAccount, amount, payee: c.merchant, rememberDigits: true };
    resolve.mutate(
      {
        id: c.id,
        input: bill ? { ...common, type: "transfer", toAccountId: chosenCard } : { ...common, type, categoryId: chosenCategory },
      },
      {
        onError: (e) => {
          const fields = e instanceof ApiError && e.issues.length ? resolveErrors(e.issues) : {};
          setErrors(Object.keys(fields).length ? fields : { form: describeError(e, bill ? "save the bill payment" : "add the payment") });
        },
      },
    );
  };

  return (
    <li className="flex flex-col gap-4 py-2">
      <ListRow
        as="static"
        leading={<RowIcon icon={MessageSquareText} />}
        title={c.merchant || c.bankName || c.sender || "Bank message"}
        subtitle={c.reason ? REASON_TEXT[c.reason] : "Waiting"}
        amount={known ? { text: signedAmount(c.type!, c.amount!, { currency: c.currency ?? undefined }), tone: c.type === "income" ? "income" : "ink" } : { text: "No amount read", tone: "muted" }}
      >
        <span className="block">
          <SourceLine capture={c} />
        </span>
      </ListRow>
      {live.length === 0 && !accountsQ.isPending ? (
        <div className="px-3">
          <InlineMessage warn message="You have no accounts yet, so this payment has nowhere to go." />
        </div>
      ) : (
        <div className="grid grid-cols-1 gap-3 px-3 sm:grid-cols-2">
          {isBill || !known ? (
            <div className="flex flex-col gap-1.5">
              <label htmlFor={id("kind")} className="text-footnote text-ink2">
                What was it?
              </label>
              <NativeSelect id={id("kind")} value={kind} onChange={(e) => setKind(e.target.value as Kind)}>
                {(isBill ? (["bill", "expense", "income"] as const) : (["expense", "income"] as const)).map((k) => (
                  <option key={k} value={k}>
                    {KIND_LABELS[k]}
                  </option>
                ))}
              </NativeSelect>
            </div>
          ) : null}
          {!known ? (
            <div className="flex flex-col gap-1.5">
              <label htmlFor={id("amount")} className="text-footnote text-ink2">
                Amount
              </label>
              <Input
                id={id("amount")}
                inputMode="decimal"
                placeholder="250"
                value={amountText}
                onChange={(e) => {
                  setAmountText(e.target.value.replace(/[^\d.]/g, ""));
                  clear("amount");
                }}
                aria-invalid={!!errors.amount}
                aria-describedby={errors.amount ? id("amount-error") : undefined}
                className="tabular"
              />
              <FieldMessage id={id("amount-error")} message={errors.amount} />
            </div>
          ) : null}
          <div className="flex flex-col gap-1.5">
            <label id={id("account-label")} htmlFor={id("account")} className="text-footnote text-ink2">
              {bill ? "Paid from" : "Account"}
            </label>
            <AccountPicker
              id={id("account")}
              label={bill ? "Paid from" : "Account"}
              labelId={id("account-label")}
              accounts={bill ? payers : (accountsQ.data ?? [])}
              value={chosenAccount}
              onChange={(v) => {
                setAccountId(v);
                clear("accountId");
              }}
              invalid={!!errors.accountId}
              describedBy={errors.accountId ? id("account-error") : undefined}
            />
            <FieldMessage id={id("account-error")} message={errors.accountId} />
          </div>
          {bill ? (
            <div className="flex flex-col gap-1.5">
              <label id={id("card-label")} htmlFor={id("card")} className="text-footnote text-ink2">
                Card paid
              </label>
              {cards.length ? (
                <AccountPicker
                  id={id("card")}
                  label="Card paid"
                  labelId={id("card-label")}
                  accounts={cards}
                  value={chosenCard}
                  onChange={(v) => {
                    setToAccountId(v);
                    clear("toAccountId");
                  }}
                  invalid={!!errors.toAccountId}
                  describedBy={errors.toAccountId ? id("card-error") : undefined}
                />
              ) : (
                <p className="text-footnote text-ink2">No credit card in Trace yet. Add the card on the Accounts page to save its bill.</p>
              )}
              <FieldMessage id={id("card-error")} message={errors.toAccountId} />
            </div>
          ) : (
            <div className="flex flex-col gap-1.5">
              <label htmlFor={id("category")} className="text-footnote text-ink2">
                Category
              </label>
              <NativeSelect
                id={id("category")}
                value={chosenCategory}
                onChange={(e) => {
                  setCategoryId(e.target.value);
                  clear("categoryId");
                }}
                aria-invalid={!!errors.categoryId}
                aria-describedby={errors.categoryId ? id("category-error") : undefined}
              >
                {options.map((x) => (
                  <option key={x.id} value={x.id}>
                    {x.name}
                  </option>
                ))}
              </NativeSelect>
              <FieldMessage id={id("category-error")} message={errors.categoryId} />
            </div>
          )}
        </div>
      )}
      <div className="px-3">
        <InlineMessage warn message={errors.form} />
      </div>
      <div className="flex flex-wrap gap-2 px-3">
        {live.length === 0 && !accountsQ.isPending ? (
          <Button asChild>
            <Link to="/accounts" search={{ add: "bank" }}>
              Add an account
            </Link>
          </Button>
        ) : (
          <Button onClick={create} disabled={resolve.isPending || (bill && cards.length === 0)}>
            <Check /> {bill ? "Save bill payment" : "Add payment"}
          </Button>
        )}
        <Button variant="ghost" onClick={() => discard.mutate(c.id)} disabled={discard.isPending}>
          <Trash2 /> Discard
        </Button>
      </div>
    </li>
  );
}
