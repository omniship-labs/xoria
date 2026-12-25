#!/usr/bin/env node
// Finish the game page, <site-dir>/index.html, for the deployed site. Godot
// writes that page; this adds what belongs to the site, not to the game.
//
// Usage: node tools/web/game_page.mjs <site-dir>
//
// Adds:
// 1. The link preview: the title, words and picture that Messages, WhatsApp and
//    others show for a link to the game, invite links included. Those apps read
//    the page without running it, so every link to it shows the same preview.
// 2. site/edges.js, which colours a phone browser's bars to match the picture.
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

export const EDGES_TAG = '<script src="/about/edges.js" defer></script>';

const TITLE = 'Xoria: Ultimate Tic Tac Toe';
const WORDS = 'Nine little lands, one big game of tic-tac-toe. Play a friend or the computer, free in your browser.';

// No og:url or canonical link: an app may open that address instead of the one
// that was sent, and an invite would lose its code.
export const PREVIEW = [
  `<meta name="description" content="${WORDS}">`,
  '<meta property="og:type" content="website">',
  '<meta property="og:site_name" content="Xoria">',
  `<meta property="og:title" content="${TITLE}">`,
  `<meta property="og:description" content="${WORDS}">`,
  '<meta property="og:image" content="https://xoria.omniship.dev/about/share/xoria.jpg">',
  '<meta property="og:image:type" content="image/jpeg">',
  '<meta property="og:image:width" content="1200">',
  '<meta property="og:image:height" content="630">',
  '<meta property="og:image:alt" content="The nine lands of Xoria under the game\'s logo">',
  '<meta name="twitter:card" content="summary_large_image">',
].join('\n');

// The page with `text` put in just before `mark`, once.
function addBefore(html, mark, text) {
  if (html.includes(text)) return html;
  const i = html.lastIndexOf(mark);
  if (i < 0) throw new Error(`The game page has no ${mark}`);
  return `${html.slice(0, i)}${text}\n${html.slice(i)}`;
}

export function finishPage(html) {
  return addBefore(addBefore(html, '</head>', PREVIEW), '</body>', EDGES_TAG);
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) {
  if (process.argv.length !== 3) {
    console.error('usage: game_page.mjs <site-dir>');
    process.exit(2);
  }
  const path = join(process.argv[2], 'index.html');
  writeFileSync(path, finishPage(readFileSync(path, 'utf8')));
}
