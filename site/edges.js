/* Colours the browser's bars to match the game's picture.
 *
 * On a phone the page can't draw behind the clock or the address bar: Safari
 * and Chrome fill those with a colour of their own choosing, which was the
 * page's black. This reads the colour along the top and bottom edge of the
 * picture twice a second and hands it to the browser:
 *
 * - Safari on iOS 26 and later takes the background of a fixed box touching the
 *   edge of the screen. Two boxes do that, at 12% opacity so they can't be seen
 *   over the picture. WebKit ignores a box 10 px tall or less, or under 10%
 *   opacity (LocalFrameView::fixedContainerEdges).
 * - Older Safari and Chrome on Android take <meta name="theme-color">.
 * - The page's own background is what shows beside a phone held sideways.
 *
 * Loaded on the game page by a <script> tag the Pages deploy adds
 * (tools/web/game_page.mjs). The pure functions are exported for node tests
 * (tests/web/).
 */
(function () {
  'use strict';

  var EVERY_MS = 500;
  // The launch screen's colour (project.godot, boot_splash/bg_color).
  var LAUNCH = [235, 235, 238];

  // The average colour of a row of RGBA pixels, or null when nothing is drawn.
  function average(px) {
    var r = 0, g = 0, b = 0, n = 0;
    for (var i = 0; i + 3 < px.length; i += 4) {
      if (px[i + 3] === 0) continue;
      r += px[i]; g += px[i + 1]; b += px[i + 2]; n += 1;
    }
    return n ? [Math.round(r / n), Math.round(g / n), Math.round(b / n)] : null;
  }

  // Whether two colours differ enough to be worth a change.
  function differs(a, b) {
    return !a || !b || Math.abs(a[0] - b[0]) + Math.abs(a[1] - b[1]) + Math.abs(a[2] - b[2]) > 6;
  }

  function css(c) { return 'rgb(' + c.join(', ') + ')'; }

  // Phones and tablets only: a computer's browser has no such bars. An iPad
  // calls itself a Mac, with a touch screen.
  function wanted(ua, platform, maxTouchPoints) {
    if (/Android|iPhone|iPad|iPod/.test(ua || '')) return true;
    return /Mac/.test(platform || '') && (maxTouchPoints || 0) > 1;
  }

  var api = { average: average, differs: differs, css: css, wanted: wanted };
  if (typeof module !== 'undefined' && module.exports) {
    module.exports = api;
    return;
  }

  // ---- In the browser ------------------------------------------------------

  var nav = window.navigator;
  if (!wanted(nav.userAgent, nav.platform, nav.maxTouchPoints)) return;

  function strip(side) {
    var d = document.createElement('div');
    d.setAttribute('aria-hidden', 'true');
    d.style.cssText = 'position:fixed;left:0;right:0;' + side + ':0;height:12px;opacity:.12;' +
      'pointer-events:none;z-index:1';
    document.body.appendChild(d);
    return d;
  }

  var meta = document.querySelector('meta[name="theme-color"]');
  if (!meta) {
    meta = document.createElement('meta');
    meta.name = 'theme-color';
    document.head.appendChild(meta);
  }
  var strips = { top: strip('top'), bottom: strip('bottom') };
  var shown = { top: null, bottom: null };

  function show(side, colour) {
    if (!colour || !differs(shown[side], colour)) return;
    shown[side] = colour;
    strips[side].style.backgroundColor = css(colour);
    if (side === 'top') {
      meta.content = css(colour);
      document.documentElement.style.backgroundColor = css(colour);
      document.body.style.backgroundColor = css(colour);
    }
  }
  show('top', LAUNCH);
  show('bottom', LAUNCH);

  var canvas = document.getElementById('canvas');
  var pending = null;

  // Copies the picture's two edge rows into a buffer on the graphics card. The
  // colours are read back once the card has finished (collect), so the game
  // never waits for them.
  function copy(gl) {
    var w = gl.drawingBufferWidth;
    var h = gl.drawingBufferHeight;
    if (!w || !h || gl.isContextLost()) return;
    var oldPack = gl.getParameter(gl.PIXEL_PACK_BUFFER_BINDING);
    var oldRead = gl.getParameter(gl.READ_FRAMEBUFFER_BINDING);
    var buffer = gl.createBuffer();
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null);
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, buffer);
    gl.bufferData(gl.PIXEL_PACK_BUFFER, w * 8, gl.STREAM_READ);
    gl.readPixels(0, h - 1, w, 1, gl.RGBA, gl.UNSIGNED_BYTE, 0);
    gl.readPixels(0, 0, w, 1, gl.RGBA, gl.UNSIGNED_BYTE, w * 4);
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, oldPack);
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, oldRead);
    pending = { buffer: buffer, width: w, sync: gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0) };
    gl.flush();
  }

  function collect(gl) {
    if (gl.isContextLost()) { pending = null; return; }
    if (gl.getSyncParameter(pending.sync, gl.SYNC_STATUS) !== gl.SIGNALED) return;
    var px = new Uint8Array(pending.width * 8);
    var oldPack = gl.getParameter(gl.PIXEL_PACK_BUFFER_BINDING);
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, pending.buffer);
    gl.getBufferSubData(gl.PIXEL_PACK_BUFFER, 0, px);
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, oldPack);
    gl.deleteBuffer(pending.buffer);
    gl.deleteSync(pending.sync);
    pending = null;
    show('top', average(px.subarray(0, px.length / 2)));
    show('bottom', average(px.subarray(px.length / 2)));
  }

  setInterval(function () {
    // The loading page covers the canvas until the game has started, and only
    // the game may make the canvas's context.
    if (document.hidden || document.getElementById('status')) return;
    var gl = canvas && canvas.getContext('webgl2');
    if (!gl) return;
    if (pending) collect(gl);
    // Asked for between frames, this runs after the game has drawn the next.
    if (!pending) requestAnimationFrame(function () { if (!pending) copy(gl); });
  }, EVERY_MS);
})();
