#!/usr/bin/env node
// Finish the game page, <site-dir>/index.html, for the deployed site. Godot
// writes that page; this adds what belongs to the site, not to the game.
//
// Usage: node tools/web/game_page.mjs <site-dir>
//
// Adds site/edges.js, which colours a phone browser's bars to match the picture.
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

export const EDGES_TAG = '<script src="/about/edges.js" defer></script>';

// The page with `text` put in just before `mark`, once.
function addBefore(html, mark, text) {
  if (html.includes(text)) return html;
  const i = html.lastIndexOf(mark);
  if (i < 0) throw new Error(`The game page has no ${mark}`);
  return `${html.slice(0, i)}${text}\n${html.slice(i)}`;
}

export function finishPage(html) {
  return addBefore(html, '</body>', EDGES_TAG);
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) {
  if (process.argv.length !== 3) {
    console.error('usage: game_page.mjs <site-dir>');
    process.exit(2);
  }
  const path = join(process.argv[2], 'index.html');
  writeFileSync(path, finishPage(readFileSync(path, 'utf8')));
}
