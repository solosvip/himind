/* PROTOTYPE — ⌘K：一个框找到任何作者、分类、知识库条目、内容，也能直接执行操作（支持拼音首字母） */
(function () {
  const { h, put, go, avatar, ago } = window.HM;
  const PLACES = [...S.SOURCES.map(x => [x.n, x.ic, x.keys]), ['知识库', 'library', 'zsk zhishiku'], ['设置', 'gear', 'sz shezhi'], ['设计', 'swatch', 'sjgf sheji 设计规范']];
  let wrap = null;

  function results(q) {
    const k = q.trim().toLowerCase();
    const hit = (...xs) => !k || xs.some(x => (x || '').toLowerCase().includes(k));
    const groups = [];
    const cur = S.sel.cursor || SH.current();
    const it = cur && S.item(cur);
    // 对开着的这一条做的事：组名写这一条的标题（太长由样式截断），每行只写做什么，不在每行重复标题
    if (it) {
      const one = [{ ic: it.starred ? 'starFill' : 'star', t: it.starred ? '取消标星' : '标星', k: 'S', go: () => ACT.star([cur]), m: 'bx biaoxing star' },
        { ic: 'tag', t: '放进分类…', k: 'T', go: () => ACT.catPicker(SH.rowEl(cur) || document.querySelector('.tb-right') || document.body, [cur]), m: 'fl fenlei' },
        { ic: it.kb ? 'bookFill' : 'book', t: it.kb ? '查看知识库条目' : '进知识库…', k: 'L', go: () => ACT.ingest([cur]), m: it.kb ? 'ck chakan zsk zhishiku' : 'jzsk zhishiku' },
        { ic: 'copy', t: '复制路径给 AI', k: '⌘C', go: () => ACT.copy([cur]), m: 'fz fuzhi ai' },
        { ic: S.source(it.source).local ? 'folder' : 'external', t: ACT.origLabel(it), k: 'O', go: () => ACT.openOriginal([cur]), m: 'yt yuantie yw yuanwen dk dakai open' }].filter(a => hit(a.t, a.m));
      if (one.length) groups.push([(it.title || it.text || '').replace(/\n+/g, ' '), one]);
    }
    const acts = [{ ic: 'sidebar', t: '显示或隐藏侧栏', k: '⌥⌘S', go: () => SH.toggleScope(), m: 'xscl cl' }, { ic: 'keyboard', t: '键盘快捷键', k: '?', go: () => SH.shortcuts(), m: 'kjj' }, { ic: 'plus', t: '新建分类', go: () => { const c = S.addCat('新分类'); HM._renameCat = c.id; S.emit('cats'); }, m: 'xjfl' }].filter(a => hit(a.t, a.m));
    if (acts.length) groups.push(['操作', acts.slice(0, 4)]);
    // 前往：名字（或拼音）开头就对上的排到最前面——打「知识库」回车是去知识库，不是把这一条送进知识库
    const src = S.SRC[SH.st.ws] ? SH.st.ws : S.source('tweet').n;
    const places = [...PLACES, ['废纸篓', 'trash', 'fzl feizhilou', [src, ['废纸篓']]]].filter(([n, , m]) => (!S.SRC[n] || S.collected(S.SRC[n])) && hit(n, m))
      .map(([n, ic, m, to]) => ({ ic, t: n === '废纸篓' ? HM.pangu(src + '的废纸篓') : n, go: () => to ? go(...to) : go(n), lead: [n, ...(m || '').split(' ')].some(x => x.toLowerCase().startsWith(k)) }));
    if (k && places.length) { if (places.some(p => p.lead)) groups.unshift(['前往', places]); else groups.push(['前往', places]); }
    if (k) {
      const authors = [];
      Object.entries(S.SRC).forEach(([ws, src]) => S.authorsOf(src).forEach(a => { if (hit(a.name, a.handle) || (a.py || '').startsWith(k)) authors.push({ a, ws, src }); }));
      authors.sort((x, y) => y.a.count - x.a.count);
      if (authors.length) groups.push([`作者 · ${authors.length}`, authors.slice(0, 6).map(({ a, ws }) => ({ av: a, t: a.name, sub: `${ws} · ${a.count} 条${a.handle ? ' · @' + a.handle : ''}`, go: () => go(ws, ['作者', a.key]) }))]);
      const cats = S.C.categories.filter(c => hit(c.name)).map(c => ({ ic: 'tag', t: c.name, sub: `分类 · ${S.catCount('tweet', c.id)} 条推文`, go: () => go(S.source('tweet').n, ['分类', c.id]) }));
      if (cats.length) groups.push(['分类', cats]);
      const kb = S.K.entries.filter(e => hit(e.title, e.tags.join(' '))).slice(0, 4).map(e => ({ ic: 'book', t: e.title, sub: `知识库 · ${e.dir}`, go: () => go('知识库', [], { d: e.id }) }));
      if (kb.length) groups.push(['知识库', kb]);
      const items = [];
      for (const x of S.C.items) { if (items.length >= 6) break; if (!x.trashed && hit(x.title, x.text)) items.push(x); }
      if (items.length) groups.push(['内容', items.map(x => { const a = S.authorInfo(x); const ws = S.source(x.source).n; return { av: a, t: (x.title || x.text).replace(/\n+/g, ' ').slice(0, 48), sub: `${ws} · ${a.name} · ${ago(x.saved)}`, go: () => go(ws, [], { d: x.id }) }; })]);
      groups.push(['', [{ ic: 'search', t: `在全部内容里搜「${q.trim()}」`, sub: '列出所有搜到的', go: () => HM.search.run(q.trim()) }]]);
    }
    return groups;
  }

  function open() {
    if (wrap) return;
    let cur = 0, flat = [];
    const input = h('input', { class: 'palette-input', placeholder: '找作者、分类、内容，或者直接输入要做的事…' });
    const list = h('div', { class: 'palette-list' });
    const draw = () => {
      const groups = results(input.value);
      flat = [];
      put(list, groups.length ? groups.map(([title, rows]) => [h('div', { class: 'palette-h' }, title), rows.map(r => { const i = flat.length; flat.push(r); return h('button', { class: 'palette-row' + (i === cur ? ' hi' : ''), onmousemove: () => { if (cur !== i) { cur = i; hi(); } }, onclick: () => run(i) },
        h('span', { class: 'palette-ic' + (r.av ? ' av' : '') }, r.av ? avatar(r.av, 'xs') : icon(r.ic, 'md')), h('span', { class: 'grow' }, h('span', { class: 'palette-t' }, r.t), r.sub ? h('span', { class: 'palette-sub' }, r.sub) : null), r.k ? h('kbd', {}, r.k) : null); })])
        : h('div', { class: 'palette-empty' }, '没找到。试试作者名的拼音首字母，比如 gjxam'));
    };
    const hi = () => list.querySelectorAll('.palette-row').forEach((r, k) => { r.classList.toggle('hi', k === cur); if (k === cur) r.scrollIntoView({ block: 'nearest' }); });
    const run = i => { const r = flat[i]; close(); r && setTimeout(r.go, 60); };
    input.addEventListener('input', () => { cur = 0; draw(); });
    input.addEventListener('keydown', e => {
      if (e.key === 'ArrowDown') { e.preventDefault(); cur = Math.min(flat.length - 1, cur + 1); hi(); }
      else if (e.key === 'ArrowUp') { e.preventDefault(); cur = Math.max(0, cur - 1); hi(); }
      else if (e.key === 'Enter') { e.preventDefault(); run(cur); }
      else if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); close(); }
    });
    const panel = h('div', { class: 'palette' }, h('div', { class: 'palette-top' }, icon('search', 'lg'), input, h('kbd', {}, 'esc')), list,
      h('div', { class: 'palette-foot' }, h('span', {}, h('kbd', {}, '↑'), h('kbd', {}, '↓'), ' 选择'), h('span', {}, h('kbd', {}, '↩'), ' 打开'), h('span', { class: 'grow' }), h('span', {}, '支持拼音首字母')));
    wrap = h('div', { class: 'palette-wrap', onmousedown: e => { if (e.target === wrap) close(); } }, panel);
    document.body.append(wrap);
    MO.animate(panel, [{ opacity: 0, transform: 'translateY(-10px) scale(.98)' }, { opacity: 1, transform: 'none' }], { d: 'control', ease: 'control' });
    draw();
    setTimeout(() => input.focus());
  }
  function close() {
    if (!wrap) return;
    const w = wrap; wrap = null;
    MO.animate(w.firstChild, [{ opacity: 1 }, { opacity: 0, transform: 'scale(.98)' }], { d: 'fast', ease: 'out', fill: 'forwards' }).finished.then(() => w.remove());
  }
  window.PALETTE = { open, close };
})();
