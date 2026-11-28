import type { ComponentType } from "react";
import { CaptureVisual } from "./components/capture-visual";
import { InsightVisual } from "./components/insight-visual";
import { PrivacyVisual } from "./components/privacy-visual";

/**
 * What the tour says (original onboarding_screen.dart, Android wording): one
 * idea per page: what it does, why it's safe, what you get.
 */
export const tour: { title: string; body: string; Visual: ComponentType }[] = [
  {
    title: "Every bank alert,\nturned into a record",
    body: "Payment texts and bank-app notifications are read on this phone and added to your ledger. No typing.",
    Visual: CaptureVisual,
  },
  {
    title: "Private by design",
    body: "Only real bank messages are kept. One-time passwords are dropped, and everything is encrypted on your phone.",
    Visual: PrivacyVisual,
  },
  {
    title: "See where it goes",
    body: "Balances, monthly spending and categories at a glance. Anything uncertain waits for one tap to confirm.",
    Visual: InsightVisual,
  },
];
