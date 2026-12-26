#!/usr/bin/env node
// Put the install banner on the deployed site (issue #290).
//
// Usage: node tools/web/install_links.mjs <site-dir>
//
// 1. Fills "downloads" in <site-dir>/about/install/links.json with the newest
//    file for each device from GitHub Releases (nightly prereleases count).
// 2. Adds the banner's <script> to the game pages, <site-dir>/index.html and
//    the nightly's <site-dir>/latest/index.html.
// 3. Once links.json has an appStoreId, adds Safari's own app banner tag
//    (apple-itunes-app) to the game page and the About page.
//
// Reads GITHUB_REPOSITORY and GH_TOKEN (or GITHUB_TOKEN) from the environment.
// If Releases can't be read, the downloads stay empty and those devices just
// see no banner: the deploy never fails because of this.
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

// Which Release file each device gets. Names come from build-xoria.yml.
export const ASSETS = {
  android: /-android\.apk$/,
  mac: /-macos\.zip$/,
  windows: /-windows-x86_64\.zip$/,
  linux: /-linux-x86_64\.zip$/,
};

export const BANNER_TAG = '<script src="/about/install/banner.js" data-place="game" defer></script>';

// For each device, the download URL of the newest published Release that has
// its file, or "" if none does.
export function pickDownloads(releases) {
  const live = releases
    .filter((r) => !r.draft)
    .sort((a, b) => String(b.published_at || '').localeCompare(String(a.published_at || '')));
  const out = {};
  for (const [device, pattern] of Object.entries(ASSETS)) {
    out[device] = '';
    for (const r of live) {
      const asset = (r.assets || []).find((a) => pattern.test(a.name));
      if (asset) { out[device] = asset.browser_download_url; break; }
    }
  }
  return out;
}

// The game page with the banner's script added once, before </body>.
export function addBannerTag(html) {
  if (html.includes('/about/install/banner.js')) return html;
  const i = html.lastIndexOf('</body>');
  if (i < 0) return html + '\n' + BANNER_TAG + '\n';
  return html.slice(0, i) + BANNER_TAG + '\n' + html.slice(i);
}

// The page with Safari's app banner tag for this App Store ID in its <head>.
export function addAppleTag(html, appStoreId) {
  if (!appStoreId || html.includes('name="apple-itunes-app"')) return html;
  const tag = `<meta name="apple-itunes-app" content="app-id=${String(appStoreId).replace(/[^0-9]/g, '')}">`;
  const i = html.indexOf('</head>');
  if (i < 0) return tag + '\n' + html;
  return html.slice(0, i) + tag + '\n' + html.slice(i);
}

async function fetchReleases(repo, token) {
  const headers = { Accept: 'application/vnd.github+json', 'User-Agent': 'xoria-pages' };
  if (token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch(`https://api.github.com/repos/${repo}/releases?per_page=30`, { headers });
  if (!res.ok) throw new Error(`GitHub answered ${res.status}`);
  return res.json();
}

async function main(siteDir) {
  const linksPath = join(siteDir, 'about', 'install', 'links.json');
  const links = JSON.parse(readFileSync(linksPath, 'utf8'));
  const repo = process.env.GITHUB_REPOSITORY || 'omniship-labs/xoria';
  try {
    const releases = await fetchReleases(repo, process.env.GH_TOKEN || process.env.GITHUB_TOKEN);
    links.downloads = { ...links.downloads, ...pickDownloads(releases) };
  } catch (err) {
    console.log(`::warning::Install banner: could not read Releases (${err.message}); downloads stay empty.`);
  }
  writeFileSync(linksPath, JSON.stringify(links, null, 2) + '\n');
  for (const [device, url] of Object.entries(links.downloads)) {
    console.log(`${device}: ${url || '(none, no banner)'}`);
  }

  for (const gamePath of [join(siteDir, 'index.html'), join(siteDir, 'latest', 'index.html')]) {
    // Read straight away: checking first and writing later is a race.
    let html;
    try {
      html = readFileSync(gamePath, 'utf8');
    } catch (err) {
      if (err.code === 'ENOENT') continue;
      throw err;
    }
    writeFileSync(gamePath, addAppleTag(addBannerTag(html), links.appStoreId));
  }
  const aboutPath = join(siteDir, 'about', 'index.html');
  if (existsSync(aboutPath)) {
    writeFileSync(aboutPath, addAppleTag(readFileSync(aboutPath, 'utf8'), links.appStoreId));
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) {
  if (process.argv.length !== 3) {
    console.error('usage: install_links.mjs <site-dir>');
    process.exit(2);
  }
  await main(process.argv[2]);
}
