/* PROTOTYPE — 悬停说明：深灰小条，出在按钮正下方居中（下面放不下就放上方）。停 0.6 秒才出（系统自带的要等一秒多）；
   出过一个后 0.3 秒之内挪到别的按钮上，马上换过去，不再等；按下鼠标、滚动、按键时立刻收起。
   说明照旧写在按钮的 title 里；鼠标第一次碰到时挪进 data-tip，系统的慢提示就不会再出来。
   只管按钮：整块区域上的说明（评论区「按住 ⌘ 点选」这类）保留系统的慢提示，免得鼠标划过就到处冒说明 */
(function () {
  const { h, put } = window.HM;
  const DELAY = 600, WARM = 300; // WARM：上一个说明收起后这么久之内，挪到下一个按钮不用再等
  // 说明最后一段是快捷键时（⌘⌥⇧⌃ 开头，或单个键），放进 <kbd> 跟在后面、颜色更淡
  const KEY = /^(?:[⌘⌥⇧⌃]+\S+|[A-Z0-9?←→↑↓↩⌫]|Esc|空格)$/;
  const tip = h('div', { class: 'tooltip', role: 'tooltip' });   // 不叫 tip：知识库、MD 的提示框里蓝色那一类叫 tip，同名的话整块提示框会被当成悬停说明藏起来
  let cur = null, quiet = null, timer = 0, lastHide = 0;

  const target = el => el && el.closest ? el.closest('button[title], button[data-tip]') : null;
  // 每次都先看 title：有的按钮会在原地改说明（标星前后），以 title 为准
  function text(el) {
    if (el.hasAttribute('title')) {
      const t = el.getAttribute('title');
      if (!el.hasAttribute('aria-label') || el.getAttribute('aria-label') === el.dataset.tip) el.setAttribute('aria-label', t);
      el.dataset.tip = t; el.removeAttribute('title');
    }
    return el.dataset.tip;
  }
  // 菜单、浮层、弹出窗口、确认框开着或正在拖动时不出说明
  const busy = () => document.body.classList.contains('dragging') || document.querySelector('.menu, .popover, .sheet-wrap, .palette-wrap, .dialog-wrap');

  function show(el) {
    const t = text(el);
    if (!t || !el.isConnected || busy()) return;
    const parts = t.split(' '), last = parts[parts.length - 1];
    put(tip, parts.length > 1 && KEY.test(last) ? [parts.slice(0, -1).join(' '), h('kbd', {}, last)] : t);
    if (!tip.isConnected) document.body.append(tip);
    // 放在按钮下方居中，下面放不下就放上方；左右不出窗口
    const r = el.getBoundingClientRect(), w = tip.offsetWidth, ht = tip.offsetHeight, M = 8, GAP = 6;
    const below = r.bottom + GAP + ht <= innerHeight - M;
    tip.style.left = Math.max(M, Math.min(innerWidth - M - w, r.left + r.width / 2 - w / 2)) + 'px';
    tip.style.top = (below ? r.bottom + GAP : r.top - GAP - ht) + 'px';
    tip.classList.toggle('above', !below);
    tip.classList.add('on');
  }
  function hide() {
    clearTimeout(timer); cur = null;
    if (tip.classList.contains('on')) { tip.classList.remove('on'); lastHide = performance.now(); }
  }

  document.addEventListener('pointerover', e => {
    if (e.pointerType !== 'mouse') return;
    const el = target(e.target);
    if (el === cur || (el && el === quiet)) return;
    if (cur) hide();
    if (!el || el.disabled) return;
    cur = el; text(el);
    if (performance.now() - lastHide < WARM) show(el);
    else timer = setTimeout(() => cur === el && show(el), DELAY);
  }, true);
  document.addEventListener('pointerout', e => {
    if (quiet && !quiet.contains(e.relatedTarget)) quiet = null;
    if (cur && !cur.contains(e.relatedTarget)) hide();
  }, true);
  // 点过的按钮：鼠标离开之前不再出说明
  document.addEventListener('pointerdown', e => { quiet = cur || target(e.target); hide(); lastHide = 0; }, true);
  // 按钮被重画掉了，说明跟着收起
  document.addEventListener('pointermove', () => { if (cur && !cur.isConnected) hide(); }, true);
  addEventListener('scroll', hide, true);
  addEventListener('keydown', hide, true);
  addEventListener('blur', hide);
})();
