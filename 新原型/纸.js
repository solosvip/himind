/* PROTOTYPE — 纸：收藏和知识库铺的那张纸，名单在这里；设置「外观」照这份名单列出来，全应用共用一种。加一种纸就在 PAPERS 里加一行（颜色先写进 DESIGN.md 的令牌区）。
   每种纸各记各的不透明度（30%～100%）：第一次用是它的默认值，在这种纸上调过就记住，换别的纸再换回来还是调过的值；只记在内存里，刷新复原（和设置一样）。
   纸画在玻璃内容板上（窗口上的 --paper-layer，样式-纸.css 照它画），不透明度直接算进颜色里：拉满是整张纸，往回拉露出底下的玻璃 */
(function () {
  // 种：单色（一个颜色，拉满是整张不透的纸）；渐变（几个颜色从上往下排，可以淡到透明，「颜色 位置」写停在哪）；透明（不铺纸，就是玻璃内容板）
  const PAPERS = [
    { 名: '米灰', 种: '单色', 色: ['--paper-mi'], 默认: 100 },
    { 名: '白', 种: '单色', 色: ['--paper-white'], 默认: 100 },
    { 名: '淡蓝', 种: '渐变', 色: ['--paper-blue-top', '--paper-blue-bottom 72%'], 默认: 100 },
    { 名: '侧栏色', 种: '单色', 色: ['--paper-side'], 默认: 100 },
    { 名: '透明', 种: '透明' },
  ];
  const MIN = 30, MAX = 100, NONE = 'linear-gradient(transparent, transparent)';
  const tuned = {};   // 调过的：纸名 → 不透明度
  let cur = PAPERS[0].名;
  const find = n => PAPERS.find(p => p.名 === n);
  const alpha = n => tuned[n] ?? find(n).默认 ?? MAX;
  const mix = (v, a) => `color-mix(in srgb, var(${v}) ${a}%, transparent)`;
  // 这种纸照它现在的不透明度画：盖在玻璃内容板上的那一层（--paper-layer）
  function vars(n) {
    const p = find(n), a = alpha(n);
    if (p.种 === '透明') return { '--paper-layer': NONE };
    const stops = p.色.map(s => { const [v, at] = s.split(' '); return mix(v, a) + (at ? ' ' + at : ''); });
    return { '--paper-layer': `linear-gradient(${(stops.length > 1 ? stops : [stops[0], stops[0]]).join(', ')})` };
  }
  const paint = (el, n) => Object.entries(vars(n)).forEach(([k, v]) => el.style.setProperty(k, v));
  function apply() { SH.win.dataset.paper = cur; paint(SH.win, cur); }

  window.PAPER = {
    list: PAPERS, MIN, MAX, find, alpha,
    get current() { return cur; },
    paint,   // 把某种纸画到一个元素上（设置里的纸样、样张）
    choose(n) { if (find(n)) { cur = n; apply(); } },
    setAlpha(n, a) { tuned[n] = Math.min(MAX, Math.max(MIN, Math.round(a))); if (n === cur) apply(); },
  };
  apply();
})();
