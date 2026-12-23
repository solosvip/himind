/* PROTOTYPE — 搜索面板：只是一个写搜索条件的框，弹在窗口上方正中（和 ⌘K 一个位置）；回车以后面板关掉，结果显示在主列表里（搜索.js 的结果页）。面板里不出搜索结果。
   从哪里打开，框里就先放好哪里的条件：列表工具栏最右边的放大镜（⌘F）放这一页的——在 X 就是「X」，分类页再加分类，作者页再加作者，在结果页上就是现在搜的这些；
   侧栏最上面的「搜索全部内容」（⇧⌘F）什么都不放。条件是框里的小胶囊（来源、分类、作者、收藏时间），点 × 或光标在最前面按删除键去掉；
   框下面一排「＋来源 ＋分类 ＋作者 ＋时间」，点了在下面列出能挑的，打字能筛，↑↓ 挑、回车选；直接打字时也提示对得上的作者、分类、来源、时间（@ 开头只给作者，# 开头只给分类） */
(function () {
  const { h, put, avatar } = window.HM;
  const X = HM.search;
  const ALL = [...X.SOURCES, '知识库'];
  const KEYS = { ...Object.fromEntries(S.SOURCES.map(s => [s.n, s.keys])), 知识库: 'zsk zhishiku',
    今天: 'jt jintian', 昨天: 'zt zuotian', 本周: 'bz benzhou', 上周: 'sz shangzhou', 本月: 'by benyue', 上个月: 'sgy shanggeyue', 今年: 'jn jinnian', 去年: 'qn qunian' };   // 打拼音首字母也能找到来源和时间
  const keyHit = (n, k) => n.toLowerCase().includes(k) || KEYS[n].split(' ').some(w => w.startsWith(k));
  const KIND = { src: '来源', cat: '分类', author: '作者', time: '收藏时间' };
  const blank = () => ({ src: null, q: '', cat: null, author: null, time: null });

  // 这一页带着的条件：某个来源（它的全部、分类页、作者页）、知识库、结果页上现在搜的；废纸篓、作者目录、设置这些没有（放大镜也不出）
  function here(r = HM.route()) {
    const s = X.read(r); if (s) return { ...s };
    if (r.ws === '知识库') return { ...blank(), src: '知识库' };
    if (!S.SRC[r.ws]) return null;
    const [a, b] = r.path;
    return !a ? { ...blank(), src: r.ws } : a === '分类' && b ? { ...blank(), src: r.ws, cat: b } : a === '作者' && b ? { ...blank(), src: r.ws, author: b } : null;
  }

  let wrap = null;
  function open(c0) {
    if (wrap) return;
    let c = { ...blank(), ...c0 }, kind = null, saved = '', sug = [], hi = -1;   // kind：正在从下面挑哪一种条件；saved：挑之前框里打的字，挑完放回去
    const input = h('input', { class: 'palette-input', spellcheck: 'false', value: c.q });
    const chips = h('span', { class: 'sx-chips' }), adds = h('div', { class: 'sx-adds' }), list = h('div', { class: 'palette-list sx-sug' });
    const panel = h('div', { class: 'palette sx-panel' },
      h('div', { class: 'sx-head' }, h('div', { class: 'palette-top sx-top' }, icon('search', 'lg'), chips, input), adds), list,
      h('div', { class: 'palette-foot' }, h('span', {}, h('kbd', {}, '↩'), ' 搜索'), h('span', {}, h('kbd', {}, '↑'), h('kbd', {}, '↓'), ' 挑选'), h('span', { class: 'grow' }), h('span', {}, '@ 找作者 · # 找分类'), h('span', {}, h('kbd', {}, 'esc'), ' 关闭')));

    const chip = (lead, label, remove) => h('span', { class: 'tag sx-chip has-x' + (lead.classList.contains('avatar') ? ' has-av' : '') }, lead, h('span', { class: 'ell' }, label),
      h('button', { class: 'tag-x', title: '去掉这个条件', onmousedown: e => e.preventDefault(), onclick: () => { remove(); refresh(); } }, icon('close', 'sm')));
    const canHave = k => !(c.src === '知识库' && (k === 'cat' || k === 'author')) && !(k === 'author' && S.SRC[c.src] && !S.source(c.src).authorTitle);   // 知识库的条目不属于收藏的分类，也没有作者；自己拖进来的视频、文件也没有作者
    function draw() {
      const a = c.author && X.authorOf(c.src, c.author);
      put(chips,
        c.src ? chip(icon(X.IC[c.src], 'md'), c.src, () => { c.src = null; c.author = null; }) : null,   // 作者只属于这个来源，来源去掉作者也跟着去掉
        c.cat ? chip(icon('tag', 'md'), X.catName(c.cat), () => { c.cat = null; }) : null,
        c.author ? chip(a ? avatar(a, 'xs') : icon('people', 'md'), a ? a.name : c.author, () => { c.author = null; }) : null,
        c.time ? chip(icon('clock', 'md'), c.time, () => { c.time = null; }) : null);
      put(adds, Object.keys(KIND).filter(k => !c[k] && canHave(k)).map(k => h('button', { class: 'tag add sx-add' + (kind === k ? ' on' : ''), onmousedown: e => e.preventDefault(), onclick: () => (kind === k ? endPick() : startPick(k)) }, icon('plus', 'sm'), KIND[k])));
      input.placeholder = kind ? `挑一个${KIND[kind]}，打字能筛` : a ? `搜 ${a.name} 的内容` : c.cat ? `在「${X.catName(c.cat)}」里搜` : c.src ? HM.pangu(`在${c.src}里搜`) : c.time ? `搜${c.time}收藏的` : '搜索全部内容';
    }

    // —— 能挑的条件：某一种（按 t 筛），或者打字时各种对得上的混在一起
    function options(k, t) {
      t = t.toLowerCase();
      if (k === 'src') return ALL.filter(n => n !== c.src && (!S.SRC[n] || S.collected(S.SRC[n])) && keyHit(n, t)).map(n => ({ kind: k, n }));
      if (k === 'time') return X.TIMES.filter(x => x !== c.time && keyHit(x, t)).map(x => ({ kind: k, t: x }));
      if (k === 'cat') return S.C.categories.filter(x => x.id !== c.cat && x.name.toLowerCase().includes(t)).map(x => ({ kind: k, x }));
      const as = [];   // 作者：有来源胶囊时只在这个来源里找；名字打头对得上的、置顶的排前面，再按收藏多少
      (S.SRC[c.src] ? [c.src] : c.src ? [] : X.SOURCES).forEach(n => S.authorsOf(S.SRC[n]).forEach(a => {
        if (a.key !== c.author && (!t || S.matches({ source: S.SRC[n], author: a.key, text: '' }, t) || (a.py || '').startsWith(t))) as.push({ kind: k, n, a });
      }));
      const head = x => (t && (x.a.name.toLowerCase().startsWith(t) || (x.a.py || '').startsWith(t)) ? 0 : 1) - (x.a.pinned ? .5 : 0);
      return as.sort((x, y) => head(x) - head(y) || y.a.count - x.a.count);
    }
    const prefix = () => !kind && /^[@#]/.test(input.value.trim()) ? (input.value.trim()[0] === '@' ? 'author' : 'cat') : null;
    function suggest() {
      const t = input.value.trim(), only = kind || prefix(), k = only && !kind ? t.slice(1).trim() : t;
      if (only) return canHave(only) ? options(only, k).slice(0, 30) : [];
      if (!k) return [];
      return [...(canHave('author') ? options('author', k).slice(0, 4) : []), ...(canHave('cat') ? options('cat', k).slice(0, 3) : []), ...options('src', k).slice(0, 2), ...options('time', k).slice(0, 2)];
    }
    const label = s => s.kind === 'author' ? s.a.name : s.kind === 'cat' ? s.x.name : s.kind === 'time' ? s.t : s.n;
    function paint() {
      const k = kind ? input.value.trim() : input.value.trim().replace(/^[@#]/, '');
      put(list, sug.length ? sug.map((s, i) => h('button', { class: 'palette-row' + (i === hi ? ' hi' : ''), onmousedown: e => e.preventDefault(), onclick: () => pick(s), onmousemove: () => { if (hi !== i) { hi = i; paint(); } } },
        h('span', { class: 'palette-ic' + (s.kind === 'author' ? ' av' : '') }, s.kind === 'author' ? avatar(s.a, 'xs') : icon(s.kind === 'cat' ? 'tag' : s.kind === 'time' ? 'clock' : X.IC[s.n], 'md')),
        h('span', { class: 'grow' }, h('span', { class: 'palette-t' }, HM.tweet.mark(label(s), k))),
        h('span', { class: 'palette-sub' }, s.kind === 'author' ? `作者 · ${s.n}` : KIND[s.kind])))
        : kind || prefix() ? h('div', { class: 'palette-empty' }, `没有对得上的${KIND[kind || prefix()]}`) : null);
      const el = list.children[hi]; el && el.scrollIntoView({ block: 'nearest' });
    }
    function refresh() { draw(); sug = suggest(); hi = (kind || prefix()) && sug.length ? 0 : -1; paint(); input.focus(); }
    function startPick(k) { if (!kind) saved = input.value; kind = k; input.value = ''; refresh(); }
    function endPick() { kind = null; input.value = saved; refresh(); }
    function pick(s) {
      if (s.kind === 'author') { c.src = s.n; c.author = s.a.key; }
      if (s.kind === 'cat') c.cat = s.x.id;
      if (s.kind === 'src') { if (c.src !== s.n) c.author = null; c.src = s.n; if (s.n === '知识库') c.cat = null; }
      if (s.kind === 'time') c.time = s.t;
      if (kind) endPick(); else { input.value = ''; refresh(); }   // 打字找到的：那几个字已经变成胶囊了
    }
    // 回车：去结果页（记一步，结果页上有「‹」回到这里）。没字也没有分类、作者、时间时没什么可搜的，不动
    function submit() {
      c.q = input.value.trim();
      if (!c.q && !c.cat && !c.author && !c.time) return input.focus();
      close(); X.go(c);
    }

    input.addEventListener('input', () => { sug = suggest(); hi = (kind || prefix()) && sug.length ? 0 : -1; paint(); });
    input.addEventListener('keydown', e => {
      if (e.key === 'ArrowDown' && sug.length) { e.preventDefault(); hi = Math.min(sug.length - 1, hi + 1); paint(); }
      else if (e.key === 'ArrowUp' && sug.length) { e.preventDefault(); hi = Math.max(kind || prefix() ? 0 : -1, hi - 1); paint(); }
      else if (e.key === 'Enter') { e.preventDefault(); if (hi >= 0 && sug[hi]) pick(sug[hi]); else if (!kind && !prefix()) submit(); }
      else if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); if (kind) endPick(); else close(); }
      else if (e.key === 'Backspace' && !kind && input.selectionStart === 0 && input.selectionEnd === 0 && (c.src || c.cat || c.author || c.time)) {   // 光标在最前面再删：去掉最后一个胶囊
        e.preventDefault(); if (c.time) c.time = null; else if (c.author) c.author = null; else if (c.cat) c.cat = null; else c.src = null; refresh();
      }
    });
    wrap = h('div', { class: 'palette-wrap', onmousedown: e => { if (e.target === wrap) close(); } }, panel);
    document.body.append(wrap);
    MO.animate(panel, [{ opacity: 0, transform: 'translateY(-10px) scale(.98)' }, { opacity: 1, transform: 'none' }], { d: 'control', ease: 'control' });
    draw();
    setTimeout(() => { input.focus(); input.select(); });
  }
  function close() {
    if (!wrap) return;
    const w = wrap; wrap = null;
    MO.animate(w.firstChild, [{ opacity: 1 }, { opacity: 0, transform: 'scale(.98)' }], { d: 'fast', ease: 'out', fill: 'forwards' }).finished.then(() => w.remove());
  }

  // 侧栏最上面：长得像搜索框的按钮，点了打开面板、什么条件都不放（搜全部）；它自己从不放胶囊，所以总是一行
  put(SH.sbSearch, h('button', { class: 'field on-glass scope-search sx-entry', title: '搜索全部内容 ⇧⌘F', onclick: () => open(blank()) }, icon('search', 'md'), h('span', { class: 'grow' }, '搜索全部内容'), h('span', { class: 'kbd' }, '⇧⌘F')));

  Object.assign(X, {
    here,
    openAll: () => open(blank()),
    openHere: () => open(here() || blank()),
    // 列表工具栏最右边的放大镜：打开面板、先放好这一页的条件；在结果页上它是亮的，点开接着改现在的条件。这一页没什么可搜的（废纸篓、作者目录）就不出
    button() {
      if (!here()) return null;
      const on = !!X.read();
      return SH.cap(SH.capBtn('search', on ? '改搜索条件 ⌘F' : '在这一页里搜 ⌘F', () => X.openHere(), { on }));
    },
    // ⌘K 里「在全部内容里搜」：直接去结果页
    run: q => X.go({ ...blank(), q }),
  });
})();
