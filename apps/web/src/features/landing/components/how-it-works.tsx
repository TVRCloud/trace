

const steps = [
  {
    title: "Your bank texts you",
    body: "Every card swipe, UPI payment and salary credit already arrives as an SMS.",
  },
  {
    title: "Trace reads it on your phone",
    body: "Amount, merchant, account and date, picked out in a moment. You don't type anything.",
  },
  {
    title: "It lands in your ledger",
    body: "Categorised, counted against your budgets, and on every device you use.",
  },
];

export function HowItWorks() {
  return (
    <section className="border-y border-line2 bg-card/50" aria-labelledby="how">
      <div className="page py-[clamp(4rem,8vw,8rem)]">
        <h2 id="how" className="max-w-xl text-section">
          From SMS to sorted, on its own.
        </h2>
        <ol className="mt-12 grid grid-cols-1 gap-8 md:grid-cols-3 md:gap-6">
          {steps.map((step, i) => (
            <li key={step.title} className="relative">
              <span className="tabular font-display text-subhead font-semibold text-link" aria-hidden="true">
                0{i + 1}
              </span>
              <h3 className="mt-3 text-title2">{step.title}</h3>
              <p className="mt-2 text-callout text-ink2">{step.body}</p>
            </li>
          ))}
        </ol>
      </div>
    </section>
  );
}
