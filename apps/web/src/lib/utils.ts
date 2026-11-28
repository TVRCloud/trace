import { type as typeScale, fluidType } from "@trace/ui-tokens"
import { createCn } from "cn/config"

// Class merging that knows the Trace type scale. Without this, the merger
// reads `text-subhead` as a text *colour* and drops `text-primary-foreground`.
const kebab = (s: string) => s.replace(/([a-z0-9])([A-Z])/g, "$1-$2").toLowerCase()
const fontSizes = [...Object.keys(typeScale), ...Object.keys(fluidType)].map(kebab)

export const cn = createCn({
  extend: { classGroups: { "font-size": [{ text: fontSizes }] } },
})
