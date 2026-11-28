import { brandGradient, type ColorRoles, colors, fixed, fluidType, fonts, hero, motion, radii, rowColors, space, type } from "./index.ts";

// Builds tokens.css from the tokens: CSS variables for the web app. Light on
// :root, dark under .dark (the web app toggles that class). Run
// `pnpm --filter @trace/ui-tokens gen` after changing index.ts; css.test.ts
// fails while tokens.css is out of date.

const kebab = (s: string) => s.replace(/([a-z0-9])([A-Z])/g, "$1-$2").toLowerCase();
const rem = (px: number) => `${+(px / 16).toFixed(4)}rem`;
const em = (n: number) => `${+n.toFixed(4)}em`;

/** clamp() from min px at a 360px window to max px at 1280px. */
function fluid(min: number, max: number): string {
  const slope = (max - min) / (1280 - 360);
  const intercept = min - slope * 360;
  return `clamp(${rem(min)}, ${rem(intercept)} + ${+(slope * 100).toFixed(4)}vw, ${rem(max)})`;
}

function typeVars(): string[] {
  const out: string[] = [];
  for (const [name, style] of Object.entries(type)) {
    const k = kebab(name);
    out.push(
      `  --t-text-${k}: ${rem(style.size)};`,
      `  --t-text-${k}-leading: ${style.leading};`,
      `  --t-text-${k}-tracking: ${em(style.tracking / style.size)};`,
      `  --t-text-${k}-weight: ${style.weight};`,
    );
  }
  for (const [name, style] of Object.entries(fluidType)) {
    const k = kebab(name);
    out.push(
      `  --t-text-${k}: ${fluid(style.min, style.max)};`,
      `  --t-text-${k}-leading: ${style.leading};`,
      `  --t-text-${k}-tracking: ${em(style.tracking)};`,
      `  --t-text-${k}-weight: ${style.weight};`,
    );
  }
  return out;
}

function roles(roleColors: ColorRoles, indent: string): string {
  return Object.entries(roleColors)
    .map(([name, value]) => `${indent}--t-${kebab(name)}: ${value};`)
    .join("\n");
}

export function tokensCss(): string {
  const fixedVars = [
    ...Object.entries(fixed).map(([k, v]) => `  --t-fixed-${kebab(k)}: ${v};`),
    ...brandGradient.map((v, i) => `  --t-brand-${i + 1}: ${v};`),
    `  --t-hero-from: ${hero.gradient[0]};`,
    `  --t-hero-to: ${hero.gradient[1]};`,
    `  --t-hero-ink: ${hero.ink};`,
    `  --t-hero-ink2: ${hero.ink2};`,
    ...Object.entries(rowColors).map(([k, v]) => `  --t-row-${kebab(k)}: ${v};`),
    ...Object.entries(radii).map(([k, v]) => `  --t-radius-${kebab(k)}: ${rem(v)};`),
    ...Object.entries(space).map(([k, v]) => `  --t-space-${kebab(k)}: ${rem(v)};`),
    ...typeVars(),
    `  --t-font-text: "${fonts.text} Variable", "${fonts.text}", ui-sans-serif, system-ui, sans-serif;`,
    `  --t-font-display: "${fonts.display} Variable", "${fonts.display}", "${fonts.text} Variable", ui-sans-serif, sans-serif;`,
    `  --t-font-mono: "${fonts.mono} Variable", "${fonts.mono}", ui-monospace, monospace;`,
    `  --t-motion-fast: ${motion.fast}ms;`,
    `  --t-motion-base: ${motion.base}ms;`,
    `  --t-motion-slow: ${motion.slow}ms;`,
    `  --t-ease-settle: cubic-bezier(${motion.settle.join(", ")});`,
    `  --t-ease-spring: cubic-bezier(${motion.spring.join(", ")});`,
  ].join("\n");

  return `/* Generated from packages/ui-tokens/src/index.ts by \`pnpm --filter @trace/ui-tokens gen\`. Do not edit. */

:root {
${roles(colors.light, "  ")}
  color-scheme: light;
${fixedVars}
}

.dark {
${roles(colors.dark, "  ")}
  color-scheme: dark;
}
`;
}
