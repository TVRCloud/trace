/** Build release (git commit in CI, "dev" locally), from vite.config.ts. */
declare const __APP_RELEASE__: string;

interface ImportMetaEnv {
  /** Sentry DSN for the web app; public by design. Empty turns error tracking off. */
  readonly VITE_SENTRY_DSN?: string;
}
