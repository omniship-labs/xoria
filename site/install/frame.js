/* <xoria-header> and <xoria-footer>: the top and bottom of the info page, the
 * privacy page and the testing guides, written once. The info page puts its own
 * larger heading inside the header. The link written inside each element stays when
 * scripts don't run.
 */
(function () {
  'use strict';
  var about = document.currentScript.src.replace(/install\/[^/]*$/, '');
  var REPO = 'https://github.com/omniship-labs/xoria';

  var style = document.createElement('style');
  style.textContent = [
    'xoria-header{display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:12px 24px;border-bottom:1px solid rgba(46,38,32,.14);padding-bottom:12px;margin-bottom:24px}',
    'xoria-header a>img{display:block;width:150px;height:auto;margin-left:-6px}',
    'xoria-header nav{display:flex;flex-wrap:wrap;gap:4px 18px}',
    'xoria-header nav a{color:inherit;text-decoration:none;padding:8px 0}',
    'xoria-header nav a:hover{text-decoration:underline}',
    'xoria-footer{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:16px 24px;color:#6B5E52;font-size:.9rem;border-top:1px solid rgba(46,38,32,.14);padding-top:20px;margin-top:56px}',
    'xoria-footer a{color:inherit}'
  ].join('');
  document.head.appendChild(style);

  // away: the link leaves the site, so it opens in a new tab.
  function link(href, text, away) {
    var a = document.createElement('a');
    a.href = href;
    a.textContent = text;
    if (away) {
      a.target = '_blank';
      a.rel = 'noopener';
    }
    return a;
  }

  customElements.define('xoria-header', class extends HTMLElement {
    connectedCallback() {
      // The info page writes its own larger heading inside the element.
      var own = this.querySelector('h1');
      var home = link(about, '');
      var mark = document.createElement('img');
      mark.src = about + 'wordmark.svg';
      mark.alt = 'Xoria: Ultimate Tic Tac Toe';
      mark.width = 707;
      mark.height = 265;
      home.appendChild(mark);
      var nav = document.createElement('nav');
      nav.setAttribute('aria-label', 'Site');
      nav.append(link(about + '#rules', 'How to play'), link(about + '#get', 'Get Xoria'),
        link(about + '#press', 'Press kit'), link(about + 'testing/', 'Testing'), link(about + '../', 'Play'));
      this.replaceChildren(own || home, nav);
    }
  });

  customElements.define('xoria-footer', class extends HTMLElement {
    connectedCallback() {
      var links = document.createElement('span');
      links.append(link(REPO, 'Source on GitHub', true), ' · ',
        link(REPO + '/blob/main/LICENSING.md', 'Licence', true), ' · ',
        link(about + 'privacy/', 'Privacy'));
      this.replaceChildren(document.createElement('omniship-byline'), links);
    }
  });
})();
