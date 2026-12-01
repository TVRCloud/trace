import { Link } from "@tanstack/react-router";

/** The line under the sign-up button: using Trace means accepting the terms and the privacy policy. */
export function LegalConsent() {
  return (
    <p className="mt-4 text-center text-footnote text-ink3">
      By creating an account you agree to the{" "}
      <Link to="/terms" className="text-ink2 underline underline-offset-2 hover:text-ink">Terms of use</Link> and the{" "}
      <Link to="/privacy" className="text-ink2 underline underline-offset-2 hover:text-ink">Privacy policy</Link>.
    </p>
  );
}
