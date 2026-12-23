#!/usr/bin/env node
// Turns design-beacon's colour tokens, with Xoria's skin over them
// (tools/theme/xoria.css), into game/ui/theme_tokens.gd: one dictionary of
// colours for Light and one for Dark. The UI reads colours only from there,
// through XoriaPalette.
//
//   node tools/theme/export_theme.mjs            fetch design-beacon at BEACON_REF
//   node tools/theme/export_theme.mjs --beacon DIR   read DIR/src/tokens/colors.css
//                                                (a checkout, or the npm package)
//   node tools/theme/export_theme.mjs --check    fail if the committed file differs
//
// design-beacon is a public repository, so the default needs no token. Node 18
// or newer, no packages.

import { readFile, writeFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

// The design-beacon commit the tokens come from. Move it on purpose, then run
// the export and look at both themes.
export const BEACON_REF = "b08fc09342e5cb2432c2ea72f5bab1057acd4d57";
const BEACON_URL = `https://raw.githubusercontent.com/omniship-labs/design-beacon/${BEACON_REF}/src/tokens/colors.css`;

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = join(HERE, "..", "..");
const SKIN = join(HERE, "xoria.css");
const OUT = join(ROOT, "game", "ui", "theme_tokens.gd");

// Palette name in the game -> token. Every name needs a value in both themes.
export const TOKENS = {
  CREAM: "--text-strong",
  SOFT: "--text-body",
  MUTED: "--text-muted",
  INK: "--text-on-accent",
  BACKDROP: "--surface-page",
  PANEL_SOFT: "--xoria-panel-soft",
  GLASS: "--xoria-glass",
  GLASS_EDGE: "--xoria-glass-edge",
  GLASS_SHADOW: "--xoria-glass-shadow",
  BUTTON: "--xoria-button",
  BUTTON_EDGE: "--xoria-button-edge",
  BUTTON_HOVER: "--xoria-button-hover",
  PRIMARY: "--accent",
  PRIMARY_HOVER: "--accent-press",
  TRACK: "--xoria-track",
  TRACK_EDGE: "--xoria-track-edge",
  SWITCH_OFF: "--xoria-switch-off",
  DIVIDER: "--border",
  FOCUS: "--focus-ring",
  DANGER: "--xoria-danger",
  DANGER_EDGE: "--xoria-danger-edge",
  NEAR: "--xoria-near",
  AWAY: "--xoria-away",
  ROW: "--xoria-row",
  ROW_EDGE: "--xoria-row-edge",
  MAP_LAND: "--xoria-map-land",
  MAP_TIED: "--xoria-map-tied",
  CROSS: "--xoria-cross",
  RING: "--xoria-ring",
  COMPUTER: "--xoria-computer",
};

// Every `selector { --name: value; }` block, comments removed.
export function parseBlocks(css) {
  const blocks = [];
  const clean = css.replace(/\/\*[\s\S]*?\*\//g, "");
  const re = /([^{}]+)\{([^{}]*)\}/g;
  let m;
  while ((m = re.exec(clean))) {
    const selector = m[1].trim().replace(/\s+/g, " ").replace(/'/g, '"');
    const vars = {};
    for (const d of m[2].split(";")) {
      const i = d.indexOf(":");
      if (i < 0) continue;
      const name = d.slice(0, i).trim();
      if (name.startsWith("--")) vars[name] = d.slice(i + 1).trim();
    }
    blocks.push({ selector, vars });
  }
  return blocks;
}

function pick(blocks, selector) {
  const out = {};
  for (const b of blocks) if (b.selector === selector) Object.assign(out, b.vars);
  return out;
}

// The variables one theme sees, in cascade order.
export function themeVars(beaconCss, skinCss, dark) {
  const beacon = parseBlocks(beaconCss);
  const skin = parseBlocks(skinCss);
  const vars = { ...pick(beacon, ":root") };
  if (dark) Object.assign(vars, pick(beacon, '[data-theme="dark"]'));
  Object.assign(vars, pick(skin, '[data-brand="xoria"]'));
  if (dark) Object.assign(vars, pick(skin, '[data-brand="xoria"][data-theme="dark"]'));
  return vars;
}

export function resolve(vars, name, seen = new Set()) {
  if (seen.has(name)) throw new Error(`token loop at ${name}`);
  seen.add(name);
  const v = vars[name];
  if (v === undefined) throw new Error(`no value for ${name}`);
  const ref = /^var\(\s*(--[\w-]+)\s*\)$/.exec(v);
  return ref ? resolve(vars, ref[1], seen) : v;
}

// A CSS colour (#rgb, #rrggbb, #rrggbbaa, rgb(), rgba()) as [r, g, b, a] in 0..1.
export function parseColour(text) {
  const t = text.trim().toLowerCase();
  let m = /^#([0-9a-f]{3,8})$/.exec(t);
  if (m) {
    let h = m[1];
    if (h.length === 3) h = [...h].map((c) => c + c).join("");
    if (h.length !== 6 && h.length !== 8) throw new Error(`bad colour ${text}`);
    const n = (i) => parseInt(h.slice(i, i + 2), 16) / 255;
    return [n(0), n(2), n(4), h.length === 8 ? n(6) : 1];
  }
  m = /^rgba?\(([^)]*)\)$/.exec(t);
  if (m) {
    const p = m[1].split(/[\s,\/]+/).filter(Boolean).map(Number);
    if (p.length < 3 || p.some(Number.isNaN)) throw new Error(`bad colour ${text}`);
    return [p[0] / 255, p[1] / 255, p[2] / 255, p.length > 3 ? p[3] : 1];
  }
  throw new Error(`not a colour: ${text}`);
}

const num = (x) => {
  const s = (Math.round(x * 10000) / 10000).toString();
  return s.includes(".") ? s : s + ".0";
};

export function exportTokens(beaconCss, skinCss) {
  const themes = {};
  for (const [label, dark] of [["LIGHT", false], ["DARK", true]]) {
    const vars = themeVars(beaconCss, skinCss, dark);
    themes[label] = {};
    for (const [key, token] of Object.entries(TOKENS)) {
      themes[label][key] = parseColour(resolve(vars, token));
    }
  }
  return themes;
}

export function render(themes) {
  const lines = [
    "class_name XoriaThemeTokens",
    "extends RefCounted",
    "## Made by tools/theme/export_theme.mjs from design-beacon's tokens",
    `## (commit ${BEACON_REF.slice(0, 12)}) and tools/theme/xoria.css. Don't edit by`,
    "## hand: change the skin and run the export again.",
    "",
  ];
  for (const [label, colours] of Object.entries(themes)) {
    lines.push(`const ${label} := {`);
    for (const [key, [r, g, b, a]] of Object.entries(colours)) {
      lines.push(`\t"${key}": Color(${num(r)}, ${num(g)}, ${num(b)}, ${num(a)}),`);
    }
    lines.push("}", "");
  }
  return lines.join("\n");
}

async function beaconCss(dir) {
  if (dir) return readFile(join(dir, "src", "tokens", "colors.css"), "utf8");
  const res = await fetch(BEACON_URL);
  if (!res.ok) throw new Error(`design-beacon fetch failed: ${res.status} ${BEACON_URL}`);
  return res.text();
}

async function main(argv) {
  const i = argv.indexOf("--beacon");
  const dir = i >= 0 ? argv[i + 1] : null;
  const text = render(exportTokens(await beaconCss(dir), await readFile(SKIN, "utf8")));
  if (argv.includes("--check")) {
    const now = await readFile(OUT, "utf8").catch(() => "");
    if (now !== text) {
      console.error("game/ui/theme_tokens.gd is out of date: run node tools/theme/export_theme.mjs");
      process.exit(1);
    }
    console.log("theme_tokens.gd is up to date");
    return;
  }
  await writeFile(OUT, text);
  console.log(`wrote ${OUT}`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2)).catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}
