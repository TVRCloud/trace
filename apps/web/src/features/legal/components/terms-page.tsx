import { CONTACT_LABEL, CONTACT_URL } from "../utils/legal-info";
import { LegalLayout } from "./legal-layout";
import { LegalSection } from "./legal-section";

/** The terms of use. Plain and short on purpose; the owner should have them read by a lawyer before a wide launch. */
export function TermsPage() {
  return (
    <LegalLayout
      title="Terms of use"
      intro="These terms apply when you use Trace, the website and the Android app. By creating an account or using Trace you agree to them. If you do not agree, please do not use Trace."
    >
      <LegalSection title="What Trace is">
        <p>Trace is a tool for tracking your own money: accounts, cards, transactions, budgets and the payments it reads from your bank alerts. It does not move money, connect to your bank to make payments, or give financial, tax or legal advice.</p>
      </LegalSection>

      <LegalSection title="Your account">
        <ul>
          <li>You must be old enough to agree to these terms where you live (18 in India), and the details you give must be true.</li>
          <li>Keep your password and your phone private. You are responsible for what happens under your account.</li>
          <li>Tell us if you think someone else has got into your account.</li>
        </ul>
      </LegalSection>

      <LegalSection title="Check what Trace shows you">
        <p>Trace reads bank messages automatically, and bank messages come in many formats. Some payments may be missed, filed under the wrong account or category, or counted twice. Treat the figures as a helpful record, not as a statement from your bank. Your bank's own records come first.</p>
      </LegalSection>

      <LegalSection title="Using it properly">
        <ul>
          <li>Use Trace only for your own finances and within the law.</li>
          <li>Do not try to break, overload or reverse engineer the service, or to reach other people's data.</li>
          <li>Do not use it to collect or process other people's messages without their permission.</li>
        </ul>
      </LegalSection>

      <LegalSection title="The Android app">
        <p>The Android app is installed from the project's releases rather than from an app store, and it updates itself on your request. Android and Google Play Protect may warn you when you install it. You choose to install it and to give it each permission, and you can take a permission back at any time.</p>
      </LegalSection>

      <LegalSection title="Your data">
        <p>Your data stays yours. How we handle it is described in the <a href="/privacy" className="text-ink underline underline-offset-2">privacy policy</a>.</p>
      </LegalSection>

      <LegalSection title="Availability and changes">
        <p>Trace is provided free and as it is. We try to keep it running and correct, but we cannot promise it will always be available or free of errors, and we may change or stop features. If we plan to end the service, we will give notice in the app where we can, so you can take your data out.</p>
      </LegalSection>

      <LegalSection title="Limits on our responsibility">
        <p>To the extent the law allows, Trace is not liable for losses that come from relying on its figures, from missed or wrong captures, or from the service being unavailable. Nothing here limits any right you have by law that cannot be limited.</p>
      </LegalSection>

      <LegalSection title="Ending">
        <p>You can stop using Trace and delete your account yourself at any time in Settings. Deleting is immediate and permanent: your data cannot be restored. We may suspend an account that breaks these terms or harms the service.</p>
      </LegalSection>

      <LegalSection title="Changes to these terms">
        <p>If we change these terms in a way that matters, we will update the date at the top. Using Trace after that means you accept the new terms.</p>
      </LegalSection>

      <LegalSection title="Governing law and contact">
        <p>These terms are governed by the laws of India. Questions: reach us through <a href={CONTACT_URL} className="text-ink underline underline-offset-2" rel="noreferrer">{CONTACT_LABEL}</a>.</p>
      </LegalSection>
    </LegalLayout>
  );
}
