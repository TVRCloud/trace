// @vitest-environment jsdom
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, beforeAll, describe, expect, it } from "vitest";
import { emptyFormState, renameAccount } from "../utils/bank-fields";
import { AccountFormFields } from "./account-form-fields";

afterEach(cleanup);
// The bank picker asks for the window's width.
beforeAll(() => {
  window.matchMedia = () => ({ matches: false, addEventListener: () => {}, removeEventListener: () => {} }) as unknown as MediaQueryList;
});

const fields = (values = emptyFormState("bank"), errors = {}) =>
  render(
    <QueryClientProvider client={new QueryClient()}>
      <AccountFormFields values={values} errors={errors} set={() => {}} rename={() => {}} pickBank={() => {}} editing={false} accounts={[]} selfId={null} moreOpen={false} />
    </QueryClientProvider>,
  );
const more = () => screen.getByRole("button", { name: "More details" });
const isHidden = (label: string) => screen.getByLabelText(label).closest("[hidden]") !== null;

describe("AccountFormFields", () => {
  it("shows name and balance, with the rest closed and the guessed bank said", () => {
    fields(renameAccount(emptyFormState("bank"), "HDFC savings"));
    expect(isHidden("Name")).toBe(false);
    expect(isHidden("Starting balance")).toBe(false);
    expect(isHidden("Last 4 digits in bank messages")).toBe(true);
    expect(more().getAttribute("aria-expanded")).toBe("false");
    expect(screen.getByText("Bank: HDFC, from the name")).toBeTruthy();
  });

  it("keeps a card's limit beside what is owed", () => {
    fields(emptyFormState("credit_card"));
    expect(isHidden("Amount you owe now")).toBe(false);
    expect(isHidden("Credit limit")).toBe(false);
    expect(isHidden("Name on card")).toBe(true);
  });

  it("opens More details when a field in it has an error", () => {
    fields(emptyFormState("bank"), { matchDigits: "Use 4 digits." });
    expect(more().getAttribute("aria-expanded")).toBe("true");
    expect(isHidden("Last 4 digits in bank messages")).toBe(false);
  });
});
