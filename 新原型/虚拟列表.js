/* PROTOTYPE — 长列表：只画屏幕上看得见的那几十行，上下用占位撑出总高度。
   行高不固定：先估、画出来后量真实高度；量完把视线里的那一行钉住，不让画面跳。
   估过的高度记下来（宽度变了才重估）：几千行时每量到一行就重估全部，曾让第一次滚到的地方每帧多花 40 毫秒。
   一次最多放几千行：总高度超过约 3355 万像素浏览器就画不下了，几万条的列表由使用方分段装（replaceRows 换一批，画面不跳） */
(function () {
  const { h } = window.HM;

  function VList(scroller, { header = null, rows = [], render, estimate, overscan = 900 }) {
    const root = h('div', { class: 'vl' });
    const top = h('div', { class: 'vl-pad' }), body = h('div', { class: 'vl-body' }), bot = h('div', { class: 'vl-pad' });
    if (header) root.append(header);
    root.append(top, body, bot);
    let list = rows, hmap = new Map(), emap = new Map(), estW = 0, cache = new Map(), offs = null, s = 0, e = -1, lastW = 0, frozen = false, mounted = false;
    // 一行的高度：量过的用真实值；没量过的用估计值，估一次就记住
    function H(i, w = scroller.clientWidth) {
      const k = list[i].key, m = hmap.get(k); if (m != null) return m;
      if (w !== estW) { emap.clear(); estW = w; }
      let v = emap.get(k); if (v == null) { v = estimate(list[i], w); emap.set(k, v); }
      return v;
    }
    function offsets() {
      if (offs) return offs;
      const w = scroller.clientWidth;
      offs = new Float64Array(list.length + 1);
      for (let i = 0; i < list.length; i++) offs[i + 1] = offs[i] + H(i, w);
      return offs;
    }
    // 第一行离滚动区顶多远：滚动区的上边距 + 列表自己的上边距 + 页头
    // 滚进来的那一条停在哪：滚动区的 scroll-padding-top（工具栏下面再空 --list-top，和第一条的位置一样）
    const edge = () => HM.cssPx('scroll-padding-top', scroller);
    const base = () => HM.cssPx('padding-top', scroller) + HM.cssPx('padding-top', root) + (header ? header.offsetHeight : 0);
    function indexAt(y) { const o = offsets(); let lo = 0, hi = list.length - 1; while (lo < hi) { const m = (lo + hi + 1) >> 1; if (o[m] <= y) lo = m; else hi = m - 1; } return Math.max(0, lo); }
    function elFor(i) {
      const r = list[i];
      let el = cache.get(r.key);
      if (!el) { el = render(r); el.dataset.vk = r.key; cache.set(r.key, el); }
      return el;
    }
    // 视线里第一行：记下它在屏幕上的位置，重画后把它放回原处
    function anchor() {
      const sr = scroller.getBoundingClientRect();
      for (const el of body.children) { const b = el.getBoundingClientRect(); if (b.bottom > sr.top + 56) return { key: el.dataset.vk, top: b.top }; }
      return null;
    }
    function restore(a) {
      if (!a) return;
      const el = cache.get(a.key); if (!el || !el.isConnected) return;
      const dt = el.getBoundingClientRect().top - a.top;
      if (Math.abs(dt) > .5) scroller.scrollTop += dt;
    }
    function update({ keep = true } = {}) {
      if (!list.length) { body.replaceChildren(); top.style.height = bot.style.height = '0px'; s = 0; e = -1; return; }
      const o = offsets(), b0 = base();
      const y0 = Math.max(0, scroller.scrollTop - b0 - overscan), y1 = scroller.scrollTop - b0 + scroller.clientHeight + overscan;
      const ns = indexAt(y0), ne = Math.min(list.length - 1, Math.max(ns, indexAt(y1)));
      const a = keep ? anchor() : null;
      if (ns !== s || ne !== e || !body.children.length) {
        s = ns; e = ne;
        const want = []; for (let i = s; i <= e; i++) want.push(elFor(i));
        const keepSet = new Set(want);
        [...body.children].forEach(c => { if (!keepSet.has(c)) c.remove(); });
        let ref = body.firstChild;
        want.forEach(el => { if (el !== ref) body.insertBefore(el, ref); else ref = ref.nextSibling; });
      }
      measure();
      restore(a);
    }
    function measure() {
      let changed = false;
      for (let i = s; i <= e; i++) { const el = cache.get(list[i].key); if (!el) continue; const hh = el.offsetHeight; if (hmap.get(list[i].key) !== hh) { hmap.set(list[i].key, hh); changed = true; } }
      if (changed || !offs) offs = null;
      const o = offsets();
      top.style.height = o[s] + 'px';
      bot.style.height = Math.max(0, o[list.length] - o[e + 1]) + 'px';
    }
    // 滚动区是各页共用的：这个列表被换下页面以后（去了别的来源、重画了）自己停止监听，不然它在后台跟着每次滚动白算一遍，
    // 使用方的状态变了还会报错（X 进过作者目录再去别的来源滚动，曾每一帧报一次错）
    const gone = () => { if (!mounted || root.isConnected) return false; api.destroy(); return true; };
    let raf = 0;
    const onScroll = () => { if (raf || frozen || gone()) return; raf = requestAnimationFrame(() => { raf = 0; if (gone()) return; update(); api.onScroll && api.onScroll(); }); };
    scroller.addEventListener('scroll', onScroll, { passive: true });
    // 宽度变了（详情打开让位）：已画的行自然重新折行，没画的行改用新宽度估算
    const ro = new ResizeObserver(() => {
      if (gone()) return;
      const w = scroller.clientWidth; if (Math.abs(w - lastW) < 1) return;
      const first = !lastW; lastW = w;
      if (first) return;
      // 变窄变宽后文字重新折行，把视线里那一行钉在原处（不然打开详情、从作者页返回时看着的那条会被顶走）
      const a = anchor();
      const visible = new Set(); for (let i = s; i <= e; i++) visible.add(list[i].key);
      [...hmap.keys()].forEach(k => { if (!visible.has(k)) hmap.delete(k); });
      offs = null; measure(); restore(a);
    });
    ro.observe(scroller);

    const api = {
      el: root, get rows() { return list; },
      mount() { HM.put(scroller, root); mounted = true; lastW = scroller.clientWidth; update({ keep: false }); return api; },
      update, measure,
      setRows(rows2) { const keys = new Set(rows2.map(r => r.key)); [...cache.keys()].forEach(k => { if (!keys.has(k)) cache.delete(k); }); list = rows2; offs = null; s = 0; e = -1; body.replaceChildren(); update(); },
      // 换一批行（分段装数据时用）：视线里那一行留在屏幕上原来的位置；不在这批里的行，记下的高度和画好的样子都丢掉，内存不跟着涨
      replaceRows(rows2, { keepView = true, header: showH } = {}) {
        const a = keepView ? anchor() : null, sr = scroller.getBoundingClientRect(), keys = new Set(rows2.map(r => r.key));
        if (showH != null) api.showHeader(showH);
        [cache, hmap, emap].forEach(m => [...m.keys()].forEach(k => { if (!keys.has(k)) m.delete(k); }));
        list = rows2; offs = null; s = 0; e = -1; body.replaceChildren();
        if (a) { const i = list.findIndex(r => r.key === a.key); if (i >= 0) scroller.scrollTop = api.offsetOf(i) - (a.top - sr.top); }
        update({ keep: false }); if (a) restore(a);
      },
      // 页头（作者资料、搜索到的作者）只属于列表最上面：装的那一段不是从头开始时把它收起来
      showHeader(v) { if (header) header.style.display = v ? '' : 'none'; },
      refresh(key) { const old = cache.get(key); if (!old) return; cache.delete(key); const i = list.findIndex(r => r.key === key); if (i < 0) return; const el = elFor(i); if (old.isConnected) old.replaceWith(el); measure(); },
      refreshAll() { const a = anchor(); cache.clear(); body.replaceChildren(); s = 0; e = -1; update({ keep: false }); restore(a); },
      offsetOf(i) { return offsets()[i] + base(); }, edge, total() { return offsets()[list.length]; }, indexAt: y => indexAt(y - base()),
      scrollToKey(key, { block = 'center', smooth = false } = {}) {
        const i = list.findIndex(r => r.key === key); if (i < 0) return;
        const want = () => { const el = cache.get(key); const y = api.offsetOf(i); return block === 'start' ? y - edge() : y - scroller.clientHeight / 2 + H(i) / 2; };
        if (block === 'nearest') { const el = cache.get(key); if (el && el.isConnected) { const b = el.getBoundingClientRect(), sr = scroller.getBoundingClientRect(); const top = sr.top + edge(); if (b.top >= top - .5 && b.bottom <= sr.bottom) return; if (b.top < top) { scroller.scrollTop += b.top - top; } else scroller.scrollTop += b.bottom - sr.bottom + 12; update(); return; } }
        scroller.scrollTo({ top: Math.max(0, want()), behavior: smooth ? 'smooth' : 'auto' }); update({ keep: false });
        requestAnimationFrame(() => { const el = cache.get(key); if (el && el.isConnected && block !== 'nearest') { const b = el.getBoundingClientRect(), sr = scroller.getBoundingClientRect(); const target = block === 'start' ? sr.top + edge() : sr.top + sr.height / 2 - b.height / 2; scroller.scrollTop += b.top - target; update(); } });
      },
      freeze(v) { frozen = v; if (!v) update(); },
      destroy() { scroller.removeEventListener('scroll', onScroll); ro.disconnect(); cancelAnimationFrame(raf); },
      onScroll: null,
      range: () => [s, e],
    };
    return api;
  }
  window.VList = VList;
})();
