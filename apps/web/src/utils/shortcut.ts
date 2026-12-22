/** True on Apple platforms (Mac, iPhone, iPad), where the command key is the shortcut key. */
export function isApplePlatform(platform = typeof navigator === "undefined" ? "" : navigator.platform): boolean {
  return /mac|iphone|ipad|ipod/i.test(platform);
}

/** The search shortcut as it is written on this platform: "⌘K" on Apple, "Ctrl K" elsewhere. */
export function searchShortcut(platform?: string): string {
  return isApplePlatform(platform) ? "⌘K" : "Ctrl K";
}
