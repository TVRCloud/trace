import { requireOptionalNativeModule } from "expo";

// Trace's capture module (ADR 0025): Kotlin catches bank SMS and bank-app
// notifications into an encrypted outbox; JavaScript reads them, parses them
// and sends the parsed fields. Missing in Expo Go and on iOS: `capture` is null.

export type CaptureStatus = {
  smsEnabled: boolean;
  notificationEnabled: boolean;
  smsPermission: boolean;
  notificationAccess: boolean;
  batteryUnrestricted: boolean;
  /** Messages caught but not sent yet. */
  waiting: number;
};

export type BankApp = { packageName: string; label: string; installed: boolean; picked: boolean };

export type OutboxItem = {
  id: string;
  channel: "sms" | "notification";
  sender: string | null;
  packageName: string | null;
  text: string;
  /** SHA-256 of the normalised text, made on the phone. */
  hash: string;
  receivedAt: number;
};

type Native = {
  status(): CaptureStatus;
  setSmsEnabled(on: boolean): void;
  setNotificationEnabled(on: boolean): void;
  openNotificationAccess(): void;
  openAppDetails(): void;
  openBatterySettings(): void;
  bankApps(): BankApp[];
  setBankApps(packages: string[]): void;
  readyItems(limit: number): OutboxItem[];
  markItems(ids: string[], status: "sent" | "dropped"): void;
  syncInBackground(): void;
};

export const capture = requireOptionalNativeModule<Native>("TraceCapture");
