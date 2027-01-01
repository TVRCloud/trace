// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { Disclosure } from "./disclosure";

afterEach(cleanup);

const button = () => screen.getByRole("button", { name: "More details" });
const panel = () => document.getElementById(button().getAttribute("aria-controls")!)!;
const view = (props: { forceOpen?: boolean; defaultOpen?: boolean }) => (
  <Disclosure label="More details" note="Bank: HDFC" {...props}>
    <input aria-label="Inside" />
  </Disclosure>
);

describe("Disclosure", () => {
  it("starts closed with its note, and opens and closes on the button", () => {
    render(view({}));
    expect(button().getAttribute("aria-expanded")).toBe("false");
    expect(panel().hidden).toBe(true);
    expect(screen.getByText("Bank: HDFC")).toBeTruthy();
    fireEvent.click(button());
    expect(button().getAttribute("aria-expanded")).toBe("true");
    expect(panel().hidden).toBe(false);
    expect(screen.queryByText("Bank: HDFC")).toBeNull();
    fireEvent.click(button());
    expect(panel().hidden).toBe(true);
  });

  it("can start open", () => {
    render(view({ defaultOpen: true }));
    expect(panel().hidden).toBe(false);
  });

  it("opens when forced, and stays open while forced", () => {
    const { rerender } = render(view({}));
    rerender(view({ forceOpen: true }));
    expect(panel().hidden).toBe(false);
    fireEvent.click(button());
    expect(panel().hidden).toBe(false);
    rerender(view({}));
    expect(panel().hidden).toBe(false);
  });
});
