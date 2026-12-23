/* PROTOTYPE — 公众号、Reddit、网页（来源.js 里 look 是「文章」的）：文章列表（像 Reeder）+ 右侧打开 AI 按你的规范生成的阅读页；铺满窗口时变成「灰底上放一张白纸」。
   网页没有作者表，按网站分，头像的位置放地球图标；Reddit 的帖子在列表和阅读页上写明在哪个版块 */
(function () {
  const { h, put, go, avatar, ago, toast } = window.HM;
  const C = S.C;
  const filters = new Map();
  let views = {};

  const readMin = it => Math.max(2, Math.round(((it.summary || '').length + (it.sections || []).reduce((n, s) => n + (s.items || []).join('').length + (s.text || '').length, 0)) / 90) + 3);

  function notes(it, ws) {
    const cats = it.cats.map(cid => C.categories.find(x => x.id === cid)).filter(Boolean);
    return [cats.map(c => h('button', { class: 'tw-note', onclick: e => { e.stopPropagation(); go(ws, ['分类', c.id]); } }, '#' + c.name)),
      it.kb ? h('button', { class: 'tw-note', onclick: e => { e.stopPropagation(); go('知识库', [], { d: it.kb }); } }, icon('book', 13), '已入库') : null];
  }
  const lead = (ws, a, size) => S.source(ws).authors ? avatar(a, size) : icon(S.source(ws).ic, 16);   // 没有作者表（网页）就放来源的图标
  const where = it => it.sub ? it.sub + ' · ' : '';   // Reddit 的版块
  function row(it, ws, q) {
    const a = S.authorInfo(it), m = HM.tweet ? HM.tweet.mark : (t => t);
    const body = h('article', { class: 'ar' + (S.sel.ids.has(it.id) ? ' sel' : '') + (SH.current() === it.id ? ' open' : ''), dataset: { id: it.id },
      onclick: e => ACT.rowClick(e, it.id), oncontextmenu: e => ACT.contextMenu(e, it.id) },
      h('div', { class: 'grow' },
        h('div', { class: 'ar-title' }, m(it.title, q)),
        h('div', { class: 'ar-sum' }, m(it.summary || '', q)),
        h('div', { class: 'ar-meta' }, S.source(ws).authors ? avatar(a, 'xs') : h('span', { class: 'ar-site' }, icon(S.source(ws).ic, 13)),
          h('button', { class: 'ar-src', onclick: e => { e.stopPropagation(); go(ws, ['作者', a.key]); } }, a.name), h('span', {}, '· ' + where(it) + ago(it.saved)),
          it.starred ? h('span', { class: 'tw-star' }, icon('starFill', 12)) : null, it.page === '生成中' ? h('span', { class: 'ar-gen' }, h('span', { class: 'proc-dot running' }), '生成阅读页中') : null,
          notes(it, ws), h('span', { class: 'grow' }), h('div', { class: 'ar-acts' }, ACT.buttons(it.id, { size: 16 })))),
      it.cover ? h('div', { class: 'ar-cover', style: { backgroundImage: `url("${it.cover.src.replace(/\/\d+\/\d+$/, '/360/252')}")` } }) : null);
    return body;
  }

  function makeWS({ n: ws, id: src, word, how }) {
    function list(el, path, api) {
      api.column({ w: 760 });
      if (path[0] === '作者' && !path[1]) return HM.authorDirectory(el, api, src, ws, word);
      const key = path.join('/') || '全部', filter = filters.get(ws + key) || '全部';
      let scope = { scope: 'all' }, title = '全部' + word, q = '';
      if (path[0] === '分类') { const c = C.categories.find(x => x.id === path[1]); scope = { scope: 'cat', id: path[1] }; title = c ? c.name : '分类已删除'; }
      if (path[0] === '作者') { scope = { scope: 'author', id: path[1] }; const a = S.authorsOf(src).find(x => x.key === path[1]); title = a ? a.name : S.source(ws).authorWord; }
      if (path[0] === '废纸篓') { scope = { scope: 'trash' }; title = '废纸篓'; }
      if (path[0] === '搜索') { const c = HM.search.read(); q = c.q; scope = { scope: 'all', ...HM.search.query(c) }; title = HM.search.title(c); }
      const items = S.query(src, { ...scope, filter });
      const seg = path[0] === '废纸篓' ? null : api.segmented([['全部', '全部'], ['未读', '未读'], ['星标', '星标'], ['已入库', '已入库']], filter, f => { filters.set(ws + key, f); SH.refilter(); });
      api.toolbar({ t: title, n: items.length, r: [seg, HM.search.button()] });
      api.setOrder(items.map(i => i.id));
      views[ws] = { scope, ids: new Set(items.map(i => i.id)) };
      put(el, items.length ? h('div', { class: 'ar-list' }, items.map(it => row(it, ws, q)))
        : path[0] === '分类' && filter === '全部' && !q ? HM.catEmpty(ws, path[1])
        : h('div', { class: 'empty' }, h('div', { class: 'empty-ic' }, icon(path[0] === '废纸篓' ? 'trash' : 'doc', 24)), h('div', { class: 'empty-t' }, path[0] === '废纸篓' ? '废纸篓是空的' : q ? `没有包含「${q}」的${word}` : filter !== '全部' ? `没有${filter}的${word}` : `这里还没有${word}`),
          h('div', { class: 'empty-s' }, path[0] === '废纸篓' ? '移到废纸篓的内容会在这里，随时可以放回。' : q ? '换个词试试，或者搜作者的名字。' : how)));
    }
    function onItems(ids) {
      const v = views[ws]; if (!v || SH.st.ws !== ws) return;
      const belongs = it => it && it.source === src && (v.scope.scope === 'trash' ? it.trashed : !it.trashed);
      if ((ids || []).some(id => v.ids.has(id) !== !!belongs(S.item(id)))) { SH.refreshList(); return; }   // 外壳重画时把眼前那篇钉在原处（上面进来新的也不挤动）
      (ids || []).forEach(id => { const old = SH.rowEl(id); if (old) old.replaceWith(row(S.item(id), ws, '')); });
    }
    return {
      src, paper: true, autoOpen: true, detailKind: 'read',
      scope(el, path) { this._scope = HM.scopeColumn(el, { ws, src, path }); },
      scopeUpdate(path) { this._scope && this._scope.update(path); },
      list, onItems,
      reveal: id => { const el = SH.rowEl(id); el && el.scrollIntoView({ block: 'nearest' }); },
      detail: (el, id) => reading(el, S.item(id), ws),
      detailTitle: id => { const it = S.item(id); if (!it) return ''; const a = S.authorInfo(it); return [lead(ws, a, 'sm'), h('span', { class: 'ell' }, a.name)]; },
      detailUpdate: () => {},
    };
  }

  // —— 阅读页：AI 按你的页面规范生成（这里是示例样式）；铺满窗口时变成灰底白纸
  function section(s) {
    if (s.type === '金句') return h('figure', { class: 'rd-quote' }, h('span', { class: 'rd-quote-mark' }, '“'), h('blockquote', {}, s.text));
    if (s.type === '步骤') return h('section', { class: 'rd-sec' }, h('h2', {}, s.title), h('ol', { class: 'rd-steps' }, s.items.map(x => h('li', {}, x))));
    if (s.type === '数据') return h('section', { class: 'rd-sec' }, h('h2', {}, s.title), h('div', { class: 'rd-stats' }, s.items.map(x => h('div', { class: 'rd-stat' }, x))));
    return h('section', { class: 'rd-sec' }, h('h2', {}, s.title), h('ol', { class: 'rd-points' }, s.items.map(x => h('li', {}, x))));
  }
  function reading(el, it, ws) {
    const a = S.authorInfo(it);
    const regen = () => { it.page = '生成中'; SH.refreshDetail(); S.emit('items', [it.id]); setTimeout(() => { it.page = '已生成'; SH.refreshDetail(); S.emit('items', [it.id]); toast('阅读页面已重新生成', { ic: 'spark' }); }, 1800); };
    const head = [h('div', { class: 'rd-meta', dataset: { authorHead: '' } }, lead(ws, a, 'xs'), h('button', { class: 'ar-src', onclick: () => go(ws, ['作者', a.key]) }, a.name), h('span', {}, `· ${where(it)}${it.saved.slice(0, 10)} · 约 ${readMin(it)} 分钟读完`)),
      h('h1', { class: 'rd-title' }, it.title)];
    const body = it.page === '生成中'
      ? [h('div', { class: 'rd-gen' }, h('span', { class: 'spin' }), h('div', {}, h('b', {}, 'AI 正在按你的页面规范生成阅读页'), h('div', {}, '先显示纯文字版，生成好了会自动换上'))), ...head, h('p', { class: 'rd-plain' }, it.summary)]
      : [it.cover ? h('div', { class: 'rd-cover' }, h('img', { src: it.cover.src, alt: '', onload: e => e.target.classList.add('on') })) : null, ...head,
        h('div', { class: 'rd-summary' }, h('div', { class: 'rd-label' }, '一句话看懂'), it.summary),
        (it.sections || []).map(section)];
    put(el, h('div', { class: 'paper' }, h('article', { class: 'reading' }, body,
      h('footer', { class: 'rd-foot' }, h('span', {}, icon('spark', 14), '阅读页由 AI 按你的规范生成'), h('button', { class: 'btn plain sm', onclick: regen }, '重新生成'), h('span', { class: 'grow' }),
        h('button', { class: 'btn sm', title: it.path, dataset: { size: 13 }, onclick: e => ACT.copy([it.id], e.currentTarget) }, icon('copy', 13), '复制路径给 AI')))));
  }

  S.SOURCES.filter(s => s.look === '文章').forEach(s => { window.WS[s.n] = makeWS(s); });
})();
