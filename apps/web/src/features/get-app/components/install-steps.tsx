import { Link } from "@tanstack/react-router";
import type { ReactNode } from "react";

function Step({ n, title, children }: { n: number; title: string; children: ReactNode }) {
  return (
    <li className="grid grid-cols-[2rem_minmax(0,1fr)] gap-x-4">
      <span className="grid size-8 place-items-center rounded-full bg-card2 text-subhead font-semibold text-ink ring-1 ring-line2" aria-hidden="true">
        {n}
      </span>
      <div>
        <h3 className="text-headline text-ink">{title}</h3>
        <div className="mt-2 space-y-3 text-body text-ink2">{children}</div>
      </div>
    </li>
  );
}

/** The install guide, written for people who have never installed an app outside the Play Store. */
export function InstallSteps() {
  return (
    <ol className="space-y-8">
      <Step n={1} title="Download and open the file">
        <p>Tap the download button above. When it finishes, tap Open on the notification, or find the file in your Downloads folder in Files.</p>
        <p>
          If Android says "For your security, your phone isn't allowed to install unknown apps from this source", tap <strong>Settings</strong> and switch on{" "}
          <strong>Allow from this source</strong> for the browser or file manager you used. Then go back and tap <strong>Install</strong>. Trace gets no other access from this.
        </p>
      </Step>
      <Step n={2} title='If you see "App blocked to protect your device"'>
        <p>
          This is Google Play Protect, not a problem with your phone. Trace reads your bank texts and notifications to log your spending for you. Google blocks every app that reads SMS when it
          doesn't come from a store, and Trace isn't on the Play Store yet.
        </p>
        <p>
          Trace is safe to install. The messages are read on your phone and are never uploaded. Only the amount, merchant and date of a payment are sent, so Trace can show them to you on every
          device. Read exactly what is collected in the{" "}
          <Link to="/privacy" className="text-link hover:underline">
            privacy policy
          </Link>
          .
        </p>
        <p>The choice is yours. To install anyway, switch Play Protect's app scan off for a minute:</p>
        <ol className="list-decimal space-y-1.5 pl-5">
          <li>Open the <strong>Play Store</strong> and tap your profile picture.</li>
          <li>Tap <strong>Play Protect</strong>, then the gear icon (Settings).</li>
          <li>Turn off <strong>Scan apps with Play Protect</strong>.</li>
          <li>Go back and install Trace.</li>
          <li><strong>Turn the scan back on straight away</strong>, so your phone stays protected.</li>
        </ol>
        <p className="text-footnote text-ink3">The words on your screen may differ a little between phone makers and Android versions.</p>
      </Step>
      <Step n={3} title="Sign in and turn on bank messages">
        <p>Open Trace, sign in or create your account, and follow the screens that ask to read your bank texts and notifications. You can switch each one off later in Settings.</p>
      </Step>
      <Step n={4} title="Updates come from the app">
        <p>You only do this once. After the first install, Trace updates itself: open Settings, About, then Check for updates. Each download is checked before it installs.</p>
      </Step>
    </ol>
  );
}
