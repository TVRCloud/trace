import { CONTACT_LABEL, CONTACT_URL } from "../utils/legal-info";
import { LegalLayout } from "./legal-layout";
import { LegalSection } from "./legal-section";

/** The privacy policy. It describes what the code does (ADR 0025, 0027, 0019): keep it in step with those. */
export function PrivacyPolicyPage() {
  return (
    <LegalLayout
      title="Privacy policy"
      intro="Trace is a personal finance app for the web and Android. It reads your bank payment alerts on your phone, turns them into transactions, and shows you where your money went. This page says what Trace collects, where it goes and what you can do about it."
    >
      <LegalSection title="What we collect">
        <ul>
          <li><strong>Your account:</strong> your name, your email address and your password (stored only as a hash, never in plain text).</li>
          <li><strong>What you enter:</strong> accounts, cards, transactions, categories, budgets and settings.</li>
          <li><strong>Payments read from your phone:</strong> only the parsed result: amount, direction, merchant, the last four digits of the account or card, the time, and the sender or bank-app name. Not the message itself.</li>
          <li><strong>The outline of messages we could not read:</strong> when a message does not become a payment on its own, the app also sends an anonymous outline of it: the words with every number, amount, email address, link and phone number blanked out (for example "Rs &lbrace;amt&rbrace; debited from A/c XX9 on 9-9-9"). It is kept without your name, email or account id, so it cannot be traced back to you, and it is used only to teach Trace to read more banks' messages. See "Bank messages on your phone".</li>
          <li><strong>Sign-in records:</strong> when you sign in we keep a session with your IP address and browser or device name, so you stay signed in and we can spot misuse.</li>
          <li><strong>Crash reports:</strong> if the app or site fails, a report is sent with the error and your account id (a code, not your name or email). Names, emails, amounts, message text and account numbers are removed before it leaves your device.</li>
        </ul>
      </LegalSection>

      <LegalSection title="Bank messages on your phone">
        <p>The Android app reads incoming SMS and bank-app notifications only if you switch each one on, and only after a screen that explains it. It never reads old messages.</p>
        <ul>
          <li>On the phone, before anything is stored, the app drops one-time passwords, messages from personal numbers, messages with no payment amount, and notifications from apps you did not pick.</li>
          <li>The original text of a message stays on your phone, encrypted with a key held in the Android Keystore. It is never uploaded.</li>
          <li>We keep it so you can read it in Review: up to 30 days, and it is erased when you finish the item. Messages the app could not read are kept in a log on your phone for up to 90 days (200 at most) so you can see what was missed. Clear them any time in Settings.</li>
          <li>For a message that goes to Review, the app sends the outline described above (numbers and amounts blanked out, never the original wording of your message) along with the sender name and why it could not be used. We store it with a count, not linked to your account, so we cannot tell whose message it was. Because it is not linked to you, deleting your account does not remove it; it holds no personal details.</li>
          <li>If you choose Share on that log, a copy with numbers and details masked is created and sent to the app you pick. That only happens when you tap it.</li>
        </ul>
      </LegalSection>

      <LegalSection title="Where your data lives">
        <p>Your account and transactions are stored on Cloudflare (Workers and D1 database), which hosts Trace. Crash reports go to Sentry. Both act for us and handle your data only to run the service. Data in transit uses HTTPS.</p>
      </LegalSection>

      <LegalSection title="What we do not do">
        <ul>
          <li>No advertising and no analytics or tracking.</li>
          <li>We do not sell your data or share it with anyone for marketing.</li>
          <li>We do not read your SMS inbox as a whole, and we do not upload message text: only the parsed result and, for messages we could not read, the blanked-out outline.</li>
        </ul>
        <p>We may share data only if the law requires it.</p>
      </LegalSection>

      <LegalSection title="Your choices">
        <ul>
          <li>Turn SMS or notification capture off in the app's Settings. Reading stops at once. You can also remove the permission in Android settings.</li>
          <li>Sign out in the app to remove your session and the data cached on that phone. Uninstalling the app removes everything it stored on the phone.</li>
          <li>Edit or delete your transactions and accounts in the app or on the web at any time.</li>
          <li>Delete your account yourself in Settings, on the web or in the app: it is immediate and permanent, and needs your password. You can also contact us (below) to see or correct what we hold about you.</li>
        </ul>
      </LegalSection>

      <LegalSection title="How long we keep it">
        <p>Your account data stays until you delete your account. When you do, in Settings, it is deleted at once and for good: your account, accounts, transactions, budgets, recurring bills, captured payments, categories, settings and sign-in sessions are removed from our database, and we cannot restore them. Routine copies held by our host fall away on their normal schedule. Sign-in sessions also expire on their own. The anonymous outlines of unreadable messages are kept without any link to you, up to a fixed number, to improve the readers.</p>
      </LegalSection>

      <LegalSection title="Security">
        <p>Sign-in uses hashed passwords. The app blocks plain HTTP, encrypts what it keeps on the phone, excludes its data from Android backups, and can be locked with your fingerprint, face or screen lock. No system is perfectly safe, so keep your phone and password private.</p>
      </LegalSection>

      <LegalSection title="Children">
        <p>Trace is not meant for children, and we do not knowingly collect data from them.</p>
      </LegalSection>

      <LegalSection title="Changes">
        <p>If this policy changes in a way that matters, we will update the date at the top, and tell you in the app when the change affects what is collected.</p>
      </LegalSection>

      <LegalSection title="Contact">
        <p>
          Questions or requests about your data: reach us through{" "}
          <a href={CONTACT_URL} className="text-ink underline underline-offset-2" rel="noreferrer">{CONTACT_LABEL}</a>. That page is public, so
          do not post account details there; ask for a private way to continue and we will arrange one.
        </p>
      </LegalSection>
    </LegalLayout>
  );
}
