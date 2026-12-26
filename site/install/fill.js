/* Fills a page's links from links.json, the one list of addresses.
 * data-link="key"       a join link
 * data-download="key"   the newest file for a device
 * data-support          the support email address
 * Each element keeps a written address too, for when the list can't be read.
 */
(function () {
  'use strict';
  var base = document.currentScript.src.replace(/[^/]*$/, '');
  fetch(base + 'links.json', { cache: 'no-cache' }).then(function (r) { return r.json(); }).then(function (links) {
    var each = function (selector, fn) { document.querySelectorAll(selector).forEach(fn); };
    each('[data-link]', function (a) {
      if (links[a.dataset.link]) a.href = links[a.dataset.link];
    });
    each('[data-download]', function (a) {
      var url = (links.downloads || {})[a.dataset.download];
      if (url) a.href = url;
    });
    each('[data-support]', function (a) {
      var email = links.support;
      if (!email) return;
      var query = a.getAttribute('href').split('?')[1];
      a.href = 'mailto:' + email + (query ? '?' + query : '');
      a.textContent = email;
    });
  }).catch(function () {});
})();
