import Storage from "expo-sqlite/kv-store";

// "Tour seen" flag (original onboarding_store.dart). Any storage failure
// counts as seen: a returning user is never walled behind the tour.
const KEY = "onboarding.done";

export function loadTourDone(): boolean {
  try {
    return Storage.getItemSync(KEY) === "1";
  } catch {
    return true;
  }
}

export function saveTourDone(): void {
  try {
    Storage.setItemSync(KEY, "1");
  } catch {
    // Seen for this run anyway; the next launch shows the tour once more.
  }
}
