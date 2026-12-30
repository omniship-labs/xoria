/* Xoria install banner: suggests the app that fits the visitor's device.
 *
 * Loaded on xoria.omniship.dev by a <script> tag the Pages deploy adds:
 *   <script src="/about/install/banner.js" data-place="game" defer></script>
 * data-place is "game" (the playable page at /) or "about" (/about/).
 * Where each button goes comes from links.json beside this file.
 * Add ?noapp to the page address to keep the banner away (screenshots).
 *
 * The pure functions at the top are exported for node tests (tests/web/).
 */
(function () {
  'use strict';

  var DISMISS_KEY = 'xoria.installBanner.closed';
  var SHOW_DELAY_MS = { game: 4000, about: 800 };

  // Which kind of device the browser runs on: android, ios, mac, windows,
  // linux or other. iPads report themselves as a Mac, so a Mac with a touch
  // screen counts as an iPad.
  function pickDevice(ua, platform, maxTouchPoints) {
    ua = ua || '';
    platform = platform || '';
    if (/Android/i.test(ua)) return 'android';
    if (/iPhone|iPad|iPod/.test(ua)) return 'ios';
    if (/Mac/.test(platform || ua) && (maxTouchPoints || 0) > 1) return 'ios';
    if (/CrOS/.test(ua)) return 'other';
    if (/Windows/.test(ua)) return 'windows';
    if (/Macintosh|Mac OS X/.test(ua)) return 'mac';
    if (/Linux|X11/.test(ua)) return 'linux';
    return 'other';
  }

  // Safari itself, not another browser on iPhone or iPad (they all report
  // Safari, plus their own name).
  function isSafari(ua) {
    ua = ua || '';
    return /Safari/.test(ua) && !/CriOS|FxiOS|EdgiOS|OPiOS|GSA|DuckDuckGo|Chrome|Android/.test(ua);
  }

  // An iPhone asked for the desktop site reports itself as a Mac too, so the
  // screen's short side (in points) decides: every iPad's is 744 or more, an
  // iPhone's is well under 700, an opened iPhone Duo's included.
  function isIpad(ua, platform, maxTouchPoints, shortSide) {
    ua = ua || '';
    if (/iPad/.test(ua)) return true;
    if (shortSide > 0 && shortSide < 700) return false;
    return /Mac/.test(platform || ua) && (maxTouchPoints || 0) > 1 && !/iPhone/.test(ua);
  }

  var TAGLINE = 'Play offline, anywhere';

  function storeLinks(links) {
    return {
      appStore: links.appStoreId ? 'https://apps.apple.com/app/id' + encodeURIComponent(links.appStoreId) : '',
      playStore: links.playStore && links.appId
        ? 'https://play.google.com/store/apps/details?id=' + encodeURIComponent(links.appId) : '',
      microsoft: links.microsoftStoreId
        ? 'https://apps.microsoft.com/detail/' + encodeURIComponent(links.microsoftStoreId) : '',
      macAppStore: links.macAppStore || ''
    };
  }

  // What to offer this device, or null for no banner. An offer has a title,
  // a line and one or more actions ({label, href, small?, badge?}).
  function offerFor(device, links, opts) {
    links = links || {};
    opts = opts || {};
    var dl = links.downloads || {};
    var store = storeLinks(links);
    var one = function (title, line, label, href) {
      return href ? { device: device, title: title, line: line, actions: [{ label: label, href: href }] } : null;
    };
    switch (device) {
      case 'android':
        // Android only ever goes to Google Play: the listing once it is live,
        // until then the page that explains how to join the test.
        if (store.playStore) return one('Xoria for Android', TAGLINE, 'Get it', store.playStore);
        return one('Xoria for Android', 'Be among the first', 'Join', links.playGuide);
      case 'ios': {
        var name = opts.ipad ? 'Xoria for iPad' : 'Xoria for iPhone';
        // Safari shows its own app banner once the App Store listing is set
        // (the deploy adds the apple-itunes-app tag), so ours stays away there.
        if (store.appStore && opts.safari) return null;
        if (store.appStore) return one(name, TAGLINE, 'Get it', store.appStore);
        return one(name, 'Be among the first', 'Join', links.testFlight);
      }
      case 'mac':
        return one('Xoria for Mac', TAGLINE, store.macAppStore ? 'Get it' : 'Download', store.macAppStore || dl.mac);
      case 'windows':
        return one('Xoria for Windows', TAGLINE, store.microsoft ? 'Get it' : 'Download', store.microsoft || dl.windows);
      case 'linux':
        return one('Xoria for Linux', TAGLINE, 'Download', dl.linux);
      default: {
        var actions = [];
        if (store.appStore) actions.push({ small: 'Download on the', label: 'App Store', href: store.appStore, badge: true });
        if (store.playStore) actions.push({ small: 'GET IT ON', label: 'Google Play', href: store.playStore, badge: true });
        else if (links.playGuide) actions.push({ small: 'Test it on', label: 'Android', href: links.playGuide });
        if (store.microsoft) actions.push({ small: 'Get it from', label: 'Microsoft', href: store.microsoft, badge: true });
        if (links.releases) {
          actions.push({ small: 'Or download for', label: store.microsoft ? 'Mac, Linux' : 'Computers', href: links.releases });
        }
        if (!actions.length) return null;
        return { device: device, title: 'Get the Xoria app', line: TAGLINE, actions: actions };
      }
    }
  }

  // The invite in the page's address ("?join=KQ7RMP&from=Sunny%20Cloud"), or
  // null: only a real code, and the name as it came.
  function inviteIn(search) {
    var code = /[?&]join=([0-9A-Za-z]{6})(?=&|$)/.exec(search || '');
    if (!code) return null;
    var from = /[?&]from=([^&#]{1,200})/.exec(search);
    return { join: code[1], query: 'join=' + code[1] + (from ? '&from=' + encodeURIComponent(decode(from[1])) : '') };
  }

  function decode(text) {
    try { return decodeURIComponent(text.replace(/\+/g, ' ')); } catch (e) { return ''; }
  }

  // The same offer on an invite: a way into the app for someone who has it.
  // On phones the link itself opens the app; this is for computers, which
  // have no such links, and for Android browsers inside other apps, which
  // keep the link to themselves. Both ways carry the invite along.
  function withInvite(offer, device, links, invite) {
    if (!invite) return offer;
    var href = '';
    if (device === 'mac' || device === 'windows' || device === 'linux') {
      href = 'xoria://invite?' + invite.query;
    } else if (device === 'android' && links.appId) {
      href = 'intent://xoria.omniship.dev/?' + invite.query + '#Intent;scheme=https;package=' + links.appId + ';end';
    }
    if (!href) return offer;
    return {
      device: device,
      title: 'Have the app?',
      line: 'Join your friend there',
      actions: [{ label: 'Open', href: href, stay: true }].concat(offer ? offer.actions : [])
    };
  }

  // Whether to keep the banner away: closed before, already inside an
  // installed app, or asked not to by the page address.
  function shouldHide(env) {
    if (env.closed) return true;
    if (env.standalone) return true;
    if (/[?&]noapp\b/.test(env.search || '')) return true;
    return false;
  }

  // Whether a button's address is another site's page, not a file to save.
  function opensAway(href) {
    return /^https?:/.test(href || '') && !/\/releases\/download\//.test(href);
  }

  var api = { opensAway: opensAway, pickDevice: pickDevice, isIpad: isIpad, isSafari: isSafari, offerFor: offerFor, shouldHide: shouldHide, storeLinks: storeLinks, inviteIn: inviteIn, withInvite: withInvite };
  if (typeof module !== 'undefined' && module.exports) {
    module.exports = api;
    return;
  }

  // ---- In the browser ------------------------------------------------------

  var script = document.currentScript;
  var place = (script && script.getAttribute('data-place')) || 'about';
  // Read now: the game takes the invite off the address once it starts.
  var invite = place === 'game' ? inviteIn(window.location.search) : null;
  var base = script ? script.src.replace(/[^/]*$/, '') : '/about/install/';

  function readClosed() {
    try { return window.localStorage.getItem(DISMISS_KEY) === '1'; } catch (e) { return false; }
  }

  function rememberClosed() {
    try { window.localStorage.setItem(DISMISS_KEY, '1'); } catch (e) { /* private mode: closes for this visit */ }
  }

  var standalone = (window.matchMedia && window.matchMedia('(display-mode: standalone)').matches) ||
    window.navigator.standalone === true;
  if (shouldHide({ closed: !invite && readClosed(), standalone: standalone, search: window.location.search })) return;

  var CSS = [
    '.xo-app{position:fixed;z-index:2147483000;box-sizing:border-box;display:flex;align-items:center;gap:10px;',
    'padding:10px 6px 10px 10px;border-radius:24px;background:rgba(40,34,29,.92);border:1px solid rgba(255,246,234,.14);',
    'box-shadow:0 12px 32px rgba(20,16,12,.35);color:#FFF6EA;font:15px/1.25 Inter,system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;',
    '-webkit-backdrop-filter:blur(10px);backdrop-filter:blur(10px);transition:opacity .35s ease,transform .35s ease}',
    '.xo-app[data-hidden]{opacity:0;transform:translateY(12px);pointer-events:none}',
    '.xo-app.xo-wide{top:24px;right:24px;max-width:calc(100vw - 48px)}',
    '.xo-app.xo-narrow{left:16px;right:16px;bottom:calc(140px + env(safe-area-inset-bottom,0px))}',
    '.xo-app.xo-narrow.xo-about{bottom:calc(16px + env(safe-area-inset-bottom,0px))}',
    '.xo-app .xo-icon{flex:none;width:44px;height:44px;border-radius:12px;background:#FFF6EA;display:flex;align-items:center;justify-content:center}',
    '.xo-app .xo-icon img{width:34px;height:34px}',
    '.xo-app .xo-words{flex:1 1 auto;min-width:0;display:flex;flex-direction:column;gap:2px;margin-right:4px}',
    '.xo-app .xo-title{font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
    '.xo-app .xo-line{font-size:13px;line-height:1.3;color:#D8CBBB;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
    '.xo-app a.xo-go{flex:none;display:inline-flex;flex-direction:column;justify-content:center;min-height:44px;padding:0 16px;',
    'border-radius:999px;background:#FFE6C4;color:#2E2620;font-weight:700;text-decoration:none;white-space:nowrap;line-height:1.1}',
    '.xo-app a.xo-go small{font-size:10px;font-weight:500}',
    '.xo-app a.xo-badge{border-radius:9px;background:#000;color:#fff;border:1px solid #A6A6A6;font-weight:600;font-size:16px;padding:0 14px}',
    '.xo-app a:focus-visible,.xo-app button:focus-visible{outline:2px solid #FFE6C4;outline-offset:2px}',
    '.xo-app button.xo-close{flex:none;width:40px;height:44px;border:0;border-radius:999px;background:transparent;color:#D8CBBB;',
    'display:flex;align-items:center;justify-content:center;cursor:pointer;padding:0}',
    '.xo-app button.xo-close:hover{color:#FFF6EA}',
    '@media (max-width:640px){.xo-app.xo-many{flex-wrap:wrap}.xo-app.xo-many .xo-words{flex-basis:calc(100% - 110px)}}',
    '@media (prefers-reduced-motion:reduce){.xo-app{transition:none}.xo-app[data-hidden]{transform:none}}'
  ].join('');

  function el(tag, attrs, kids) {
    var node = document.createElement(tag);
    Object.keys(attrs || {}).forEach(function (k) { node.setAttribute(k, attrs[k]); });
    (kids || []).forEach(function (kid) {
      node.appendChild(typeof kid === 'string' ? document.createTextNode(kid) : kid);
    });
    return node;
  }

  function render(offer) {
    var style = el('style');
    style.textContent = CSS;
    document.head.appendChild(style);

    var narrow = window.matchMedia('(max-width: 640px)').matches;
    var cls = 'xo-app ' + (narrow ? 'xo-narrow' : 'xo-wide') + (place === 'about' ? ' xo-about' : '') +
      (offer.actions.length > 1 ? ' xo-many' : '');
    var box = el('aside', { 'class': cls, 'aria-label': 'Get the Xoria app', 'data-hidden': '' }, [
      el('div', { 'class': 'xo-icon' }, [el('img', { src: '/mark.svg', alt: '' })]),
      el('div', { 'class': 'xo-words' }, [
        el('div', { 'class': 'xo-title' }, [offer.title]),
        el('div', { 'class': 'xo-line' }, [offer.line])
      ])
    ]);
    offer.actions.forEach(function (a) {
      var kids = a.small ? [el('small', {}, [a.small]), a.label] : [a.label];
      var attrs = { 'class': 'xo-go' + (a.badge ? ' xo-badge' : ''), href: a.href, rel: 'noopener' };
      // Links that leave the site open in a new tab; downloads stay put.
      if (!a.stay && opensAway(a.href)) attrs.target = '_blank';
      box.appendChild(el('a', attrs, kids));
    });
    var close = el('button', { type: 'button', 'class': 'xo-close', 'aria-label': 'Not now' });
    close.innerHTML = '<svg width="18" height="18" viewBox="0 0 18 18" aria-hidden="true">' +
      '<path d="M4 4l10 10M14 4L4 14" stroke="currentColor" stroke-width="2" stroke-linecap="round" fill="none"/></svg>';
    close.addEventListener('click', function () {
      if (!invite) rememberClosed();
      box.setAttribute('data-hidden', '');
      setTimeout(function () { box.remove(); }, 400);
    });
    box.appendChild(close);
    document.body.appendChild(box);
    // Next frame, so the slide-in runs.
    requestAnimationFrame(function () { requestAnimationFrame(function () { box.removeAttribute('data-hidden'); }); });
  }

  var nav = window.navigator;
  var device = pickDevice(nav.userAgent, nav.platform, nav.maxTouchPoints);
  var screenSize = window.screen || {};
  var ipad = isIpad(nav.userAgent, nav.platform, nav.maxTouchPoints,
    Math.min(screenSize.width || 0, screenSize.height || 0));

  function start() {
    fetch(base + 'links.json', { cache: 'no-cache' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (links) {
        var offer = links && offerFor(device, links, { ipad: ipad, safari: isSafari(nav.userAgent) });
        if (links) offer = withInvite(offer, device, links, invite);
        if (offer) setTimeout(function () { render(offer); }, SHOW_DELAY_MS[place] || 1000);
      })
      .catch(function () { /* no banner */ });
  }

  if (document.readyState === 'complete') start();
  else window.addEventListener('load', start);
})();
