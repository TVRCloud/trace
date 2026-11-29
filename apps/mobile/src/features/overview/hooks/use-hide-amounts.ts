import Storage from "expo-sqlite/kv-store";
import { useState } from "react";

const KEY = "trace.hideAmounts";

/** "Hide amounts" on the hero (old eye button), remembered on this phone. */
export function useHideAmounts() {
  const [hidden, setHidden] = useState(() => Storage.getItemSync(KEY) === "1");
  const toggle = () =>
    setHidden((h) => {
      Storage.setItemSync(KEY, h ? "0" : "1");
      return !h;
    });
  return [hidden, toggle] as const;
}
