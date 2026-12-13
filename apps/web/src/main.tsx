import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { AppProvider } from "@/app/provider";
import { startTelemetry } from "@/lib/telemetry/reporter";
import { reloadOnce } from "@/utils/chunk-reload";
import "./index.css";

startTelemetry();

// Vite: a preloaded chunk is gone after a deploy. Reload once instead of failing.
window.addEventListener("vite:preloadError", (event) => {
  if (reloadOnce()) event.preventDefault();
});

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <AppProvider />
  </StrictMode>,
);
