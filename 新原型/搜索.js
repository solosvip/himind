/* PROTOTYPE — 搜索：条件怎么写进地址，和「全部内容」的结果页。写条件的弹出面板（胶囊、建议、工具栏上的放大镜）在 搜索面板.js。
   地址是唯一的真相：全部内容 #/搜索/词?分类=c-prompt&时间=本周；某个来源里 #/X/搜索/词?作者=amu_tools；没有词只有条件时路径里就不写词。
   全部内容的结果页按来源分组，每组先给前几条，「查看全部」进那个来源自己的结果页（用它自己的列表样式，X 还有时间轴）；进来就打开第一条，点一条在右边打开，不离开结果页 */
(function () {
  const { h, put, go, avatar, ago } = window.HM;
  const SOURCES = S.SOURCES.map(s => s.n);   // 和侧栏的来源同一个顺序（来源.js）
  const IC = { ...Object.fromEntries(S.SOURCES.map(s => [s.n, s.ic])), 知识库: 'library' };
  const PER = 5;   // 每组先给几条
  const mark = (t, q) => HM.tweet.mark(t, q);
  // 时间：按收藏的日子算，一周从周一开始；since 含、until 不含
  const TIMES = ['今天', '昨天', '本周', '上周', '本月', '上个月', '今年', '去年'];
  function range(t) {
    const d0 = new Date(HM.NOW); d0.setHours(0, 0, 0, 0);
    const day = n => { const x = new Date(d0); x.setDate(x.getDate() + n); return x; }, Y = d0.getFullYear(), M = d0.getMonth();
    const mon = -((d0.getDay() + 6) % 7);
    const r = { 今天: [day(0), day(1)], 昨天: [day(-1), day(0)], 本周: [day(mon), day(mon + 7)], 上周: [day(mon - 7), day(mon)],
      本月: [new Date(Y, M, 1), new Date(Y, M + 1, 1)], 上个月: [new Date(Y, M - 1, 1), new Date(Y, M, 1)], 今年: [new Date(Y, 0, 1), new Date(Y + 1, 0, 1)], 去年: [new Date(Y - 1, 0, 1), new Date(Y, 0, 1)] }[t];
    const ymd = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
    return r ? { since: ymd(r[0]), until: ymd(r[1]) } : {};
  }

  // —— 搜索条件：src 来源（在某个来源的结果页里）、q 关键词、cat 分类、author 作者（作者只属于一个来源，有作者就一定有来源）、time 收藏时间
  const X = HM.search = {
    SOURCES, IC, TIMES,
    // 现在的地址是不是搜索结果页，是的话搜的是什么
    read(r = HM.route()) {
      const all = r.ws === '搜索', inSrc = r.path[0] === '搜索' && (S.SRC[r.ws] || r.ws === '知识库');
      if (!all && !inSrc) return null;
      const src = all ? null : r.ws;
      return { src, q: (all ? r.path[0] : r.path[1]) || '', cat: src === '知识库' ? null : r.params.分类 || null, author: S.SRC[src] ? r.params.作者 || null : null, time: TIMES.includes(r.params.时间) ? r.params.时间 : null };
    },
    go(c, o = {}) {
      const params = { 分类: c.cat, 作者: c.author, 时间: c.time }, words = c.q ? [c.q] : [];
      go(c.src || '搜索', c.src ? ['搜索', ...words] : words, { ...o, params });
    },
    query: c => ({ q: c.q, cat: c.cat, author: c.author, ...range(c.time) }),   // 交给 S.query 的条件
    range,
    catName: id => (S.C.categories.find(x => x.id === id) || {}).name || '分类已删除',
    authorOf: (src, key) => S.SRC[src] ? S.authorsOf(S.SRC[src]).find(a => a.key === key) : null,
    // 结果页的标题把条件都写出来，一眼看得出在搜什么：搜索「词」 · 分类 · 作者 · 本周收藏的（来源看侧栏亮的是哪个）
    title(c) {
      const a = c.author && X.authorOf(c.src, c.author);
      return [c.q && `搜索「${c.q}」`, c.cat && X.catName(c.cat), a && a.name, c.time && `${c.time}收藏的`].filter(Boolean).join(' · ') || '搜索';
    },
  };

  // —— 全部内容的结果页
  const filters = new Map();
  let view = null;
  const snip = (t, q) => { t = (t || '').replace(/\s+/g, ' ').trim(); const i = q ? t.toLowerCase().indexOf(q.toLowerCase()) : -1; return i > 36 ? '…' + t.slice(i - 16) : t; };   // 词在后面时从词前面一点开始，两行里看得到它
  const pick = (ev, id) => { if (ev.metaKey || ev.shiftKey) return ACT.rowClick(ev, id); S.select(id, 'single', SH.order); SH.open(id); };
  const cls = id => 'sr' + (S.sel.ids.has(id) ? ' sel' : '') + (SH.current() === id ? ' open' : '');
  function row(it, q) {
    const a = S.authorInfo(it), thumb = it.cover ? it.cover.src : it.images && it.images[0] ? it.images[0].src : null;
    const main = it.title || it.text, sub = it.title ? it.summary || it.text : '';
    return h('article', { class: cls(it.id), dataset: { id: it.id }, onclick: ev => pick(ev, it.id) },
      avatar(a, 'md'),
      h('div', { class: 'sr-body' },
        h('div', { class: 'sr-meta' }, h('b', {}, mark(a.name, q)), ` · ${ago(it.saved)}`),
        h('div', { class: 'sr-text' }, mark(snip(main, q), q)),
        sub ? h('div', { class: 'sr-sub' }, mark(snip(sub, q), q)) : null),
      thumb ? h('img', { class: 'sr-thumb', src: thumb, alt: '', loading: 'lazy', draggable: 'false' }) : null);
  }
  const kbRow = (e, q) => h('article', { class: cls(e.id), dataset: { id: e.id }, onclick: ev => pick(ev, e.id) },
    h('span', { class: 'sr-ic' }, icon('library', 'lg')),
    h('div', { class: 'sr-body' },
      h('div', { class: 'sr-meta' }, h('b', {}, e.dir), ` · ${e.type}`),
      h('div', { class: 'sr-text' }, mark(e.title, q)),
      h('div', { class: 'sr-sub' }, mark(snip(e.abstract, q), q))));
  const group = (name, n, rows, more) => h('section', { class: 'sx-group' },
    h('div', { class: 'sx-gh' }, icon(IC[name], 'md'), h('span', {}, name), h('span', { class: 'count' }, String(n)),
      n > PER ? h('button', { class: 'sx-more', onclick: more }, '查看全部', icon('chevronR', 'md')) : null),
    rows);
  // 名字或拼音首字母对得上的作者，各来源一起，按收藏多少排
  function authorsBlock(q) {
    const k = q.toLowerCase(), hits = [];
    SOURCES.forEach(n => S.authorsOf(S.SRC[n]).forEach(a => { if (S.matches({ source: S.SRC[n], author: a.key, text: '' }, k) || (a.py || '').startsWith(k)) hits.push({ a, n }); }));
    if (!hits.length) return null;
    hits.sort((x, y) => y.a.count - x.a.count);
    return h('section', { class: 'search-authors no-marquee' }, h('div', { class: 'search-h' }, `作者 · ${hits.length}`),
      h('div', { class: 'search-chips' }, hits.slice(0, 12).map(({ a, n }) => h('button', { class: 'author-chip', title: `${n} · ${a.count} 条`, onclick: () => go(n, ['作者', a.key]) },
        avatar(a, 'sm'), h('span', {}, h('b', {}, mark(a.name, q)), h('i', {}, a.handle ? '@' + a.handle : n)), h('em', {}, a.count)))));
  }

  function list(el, path, api) {
    const c = X.read() || { src: null, q: path[0] || '', cat: null, author: null, time: null }, q = c.q;
    const fk = HM.href('搜索', path, null, HM.route().params), filter = filters.get(fk) || '全部';   // 同一组条件记住选的是「全部」还是「未读」……
    api.column({ w: 680 });
    const seg = api.segmented([['全部', '全部'], ['未读', '未读'], ['星标', '星标'], ['已入库', '已入库']], filter, f => { filters.set(fk, f); SH.refilter(); });
    // 各来源和知识库各一组；从哪里搜进来的，那一组排第一。知识库的条目没有未读、星标，也不属于收藏的分类，只在「全部」、有词、没有分类条件时出现
    const qy = { ...X.query(c), filter }, k = q.toLowerCase();
    const t = range(c.time), inTime = e => !c.time || (e.date >= t.since && e.date < t.until);
    const kb = filter === '全部' && !c.cat && q ? S.K.entries.filter(e => inTime(e) && (e.title + e.abstract + e.tags.join(' ')).toLowerCase().includes(k)) : [];
    const groups = [...SOURCES.map(n => ({ n, hits: S.query(S.SRC[n], qy), draw: it => row(it, q) })), { n: '知识库', hits: kb, draw: e => kbRow(e, q) }];
    const at = groups.findIndex(g => g.n === SH.st.scopeWs); if (at > 0) groups.unshift(...groups.splice(at, 1));
    const total = groups.reduce((s, g) => s + g.hits.length, 0);
    api.toolbar({ t: X.title(c), n: total, r: [seg, X.button()] });
    api.setOrder(groups.flatMap(g => g.hits.slice(0, PER).map(x => x.id)));
    view = { qy, ids: new Set(groups.flatMap(g => g.n === '知识库' ? [] : g.hits.map(i => i.id))) };
    const authors = q ? authorsBlock(q) : null;
    if (!total) return put(el, authors, h('div', { class: 'empty' }, h('div', { class: 'empty-ic' }, icon('search', 'xl')),
      h('div', { class: 'empty-t' }, filter !== '全部' ? `没有${filter}的结果` : q ? `没有找到「${q}」` : '没有符合条件的内容'), h('div', { class: 'empty-s' }, q ? '换个词试试，或者搜作者名字的拼音首字母。' : '去掉一个条件试试。')));
    put(el, h('div', { class: 'sx-list' }, authors,
      groups.filter(g => g.hits.length).map(g => group(g.n, g.hits.length, g.hits.slice(0, PER).map(g.draw), () => X.go({ ...c, src: g.n })))));
  }
  function onItems(ids) {
    if (!view) return;
    const hit = id => { const it = S.item(id); return !!it && S.query(it.source, view.qy).includes(it); };
    if (!ids || ids.some(id => view.ids.has(id) !== hit(id))) return SH.refreshList();   // 有条目进出：重画（外壳把眼前那条钉在原处）
    ids.forEach(id => { const old = SH.rowEl(id), it = S.item(id); if (old && it) old.replaceWith(row(it, view.qy.q)); });
  }

  // 右边打开的是哪个来源的，就交给那个来源去画（详情、工具栏上的按钮、阅读纸色、读的还是看的那一档宽度都用它的）
  const W = id => { const it = S.item(id); return it ? WS[S.source(it.source).n] : S.entry(id) ? WS.知识库 : null; };
  const opened = () => { const d = HM.route().d; return d ? W(d) : null; };
  window.WS.搜索 = {
    keepScope: true, autoOpen: true,
    list, onItems,
    reveal: id => { const el = SH.rowEl(id); el && el.scrollIntoView({ block: 'nearest' }); },
    hasDetail: id => !!S.entry(id),
    get paper() { const w = opened(); return !!(w && w.paper); },
    get detailKind() { const w = opened(); return w && w.detailKind; },
    detail: (el, id, api) => W(id).detail(el, id, api),
    detailTitle: id => { const w = W(id); return w && w.detailTitle ? w.detailTitle(id) : ''; },
    detailActions: id => { const w = W(id); return w && w.detailActions ? w.detailActions(id) : S.item(id) ? ACT.buttons(id, { size: 'lg', cap: true }) : []; },
    detailMore: (b, id) => { const w = W(id); w && w.detailMore && w.detailMore(b, id); },
    detailUpdate: id => { const w = W(id); if (w && w.detailUpdate) w.detailUpdate(id); else SH.refreshDetail(); },
  };
})();
