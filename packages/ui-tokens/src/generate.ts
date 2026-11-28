import { writeFileSync } from "node:fs";
import { tokensCss } from "./css.ts";

// `pnpm --filter @trace/ui-tokens gen`: rewrites tokens.css from index.ts.
writeFileSync(new URL("./tokens.css", import.meta.url), tokensCss());
console.log("Wrote packages/ui-tokens/src/tokens.css");
