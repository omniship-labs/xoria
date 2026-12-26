/* <omniship-byline>: the OmniShip Labs signature in a page footer, written once.
 * A plain web component of design-beacon's ProjectByline, footer variant
 * (which is React, and these pages are plain HTML). The link written inside
 * the element stays when scripts don't run.
 */
(function () {
  'use strict';
  var base = document.currentScript.src.replace(/[^/]*$/, '');
  var CSS = [
    'omniship-byline a{display:flex;align-items:center;gap:12px;text-decoration:none;color:inherit}',
    'omniship-byline img{width:32px;height:32px}',
    'omniship-byline b{font-weight:600}omniship-byline b span{color:#B93A12}',
    'omniship-byline small{display:block;margin-top:2px;font:11px ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;letter-spacing:.12em;text-transform:uppercase}'
  ].join('');
  var style = document.createElement('style');
  style.textContent = CSS;
  document.head.appendChild(style);
  customElements.define('omniship-byline', class extends HTMLElement {
    connectedCallback() {
      var link = document.createElement('a');
      link.href = 'https://omniship.dev/';
      link.target = '_blank';
      link.rel = 'noopener';
      link.innerHTML = '<img alt="" width="32" height="32">' +
        '<span>An <b>OmniShip <span>Labs</span></b> project<small>Open Meets New Ideas</small></span>';
      // The address is set on the element, never written into the markup.
      link.querySelector('img').src = base + '../omniship-mark.svg';
      this.replaceChildren(link);
    }
  });
})();
