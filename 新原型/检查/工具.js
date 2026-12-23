/* 检查用的小工具：跑检查.sh 把这一段和每个检查文件拼在一起，交给后台浏览器里打开的原型去跑。
   一个检查 = 一串操作 + 一条条断言：t.ok(条件, '它防的是什么问题', 实际值)、t.eq(实际, 应该, '它防的是什么问题')，
   每条记一行 ✓ 或 ✗（✗ 后面带实际看到的值），最后 return t.done()。 */
window.检查工具 = () => {
  const lines = [];
  const show = v => typeof v === 'string' ? v : JSON.stringify(v);
  const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
  const w = ms => new Promise(r => setTimeout(r, ms));
  const t = {
    w, $, $$,
    ok(cond, what, actual) { lines.push((cond ? '✓ ' : '✗ ') + what + (cond || actual === undefined ? '' : `（实际：${show(actual)}）`)); return !!cond; },
    eq(actual, want, what) { const c = show(actual) === show(want); lines.push((c ? '✓ ' : '✗ ') + what + (c ? '' : `（应该：${show(want)}；实际：${show(actual)}）`)); return c; },
    note: s => lines.push('· ' + s),
    done: () => lines.join('\n'),

    // —— 读样式数值（像素）：设计令牌（--detail-read-w 这种）或元素算好的样式（padding-left 这种），没有就是 0；
    // inner：元素去掉左右内边距以后的那一栏（正文实际排在哪、多宽）
    px: (name, el = document.documentElement) => parseFloat(getComputedStyle(el).getPropertyValue(name)) || 0,
    inner: el => { const r = el.getBoundingClientRect(), l = t.px('padding-left', el); return { x: Math.round(r.left + l), w: Math.round(r.width - l - t.px('padding-right', el)) }; },
    // 详情工具栏左右两组按钮的外沿（tbL、tbR），和它们该贴的线（L、R）：贴正文那一栏（col，详情里的内容元素）的两边，左边让开窗口按钮
    tbEdges: col => {
      const tb = $('.tb-detail'), c = t.inner(col);
      return { tbL: Math.round($('.tb-detail .tb-left > .cap').getBoundingClientRect().left), tbR: Math.round($('.tb-detail .tb-right').getBoundingClientRect().right),
        L: Math.round(Math.max(c.x, tb.getBoundingClientRect().left + t.px('--tb-min-l', tb))), R: c.x + c.w };
    },

    // —— 常用的看和点
    hash: () => decodeURIComponent(location.hash),
    title: () => ($('.tb-list .tb-h') || {}).textContent || '',
    count: () => ($('.tb-list .tb-count') || {}).textContent || '',
    detail: () => SH.win.dataset.detail,               // none / split / overlay / full
    opened: () => SH.st.d || null,
    scopeOn: () => ($('.sb .scope-row.on') || { dataset: {} }).dataset.key,
    emptyText: () => ($('.list-scroll .empty-t') || {}).textContent || '',
    sidebar: () => $$('.sb-nav .sb-row').filter(r => !r.hidden).map(r => r.dataset.ws),
    nav: async (n, ms = 900) => { $(`.sb-row[data-ws="${n}"]`).click(); await w(ms); },
    scope: async (k, ms = 900) => { $(`.sb .scope-row[data-key="${k}"]`).click(); await w(ms); },
    go: async (h, ms = 1000) => { location.hash = h; await w(ms); },   // 只改地址；不先关详情（关详情会被记成「这里我关掉了」）
    key: async (k, mods = {}, ms = 500, el = document) => { el.dispatchEvent(new KeyboardEvent('keydown', { key: k, bubbles: true, cancelable: true, ...mods })); await w(ms); },
    // 两指横划：dx < 0 是手指往右（返回），每帧 dx，共 n 帧
    swipe: async (el, dx, n, ms = 660) => { for (let k = 0; k < n; k++) { el.dispatchEvent(new WheelEvent('wheel', { deltaX: dx, deltaY: 0, bubbles: true, cancelable: true })); await w(16); } await w(ms); },
  };
  return t;
};
