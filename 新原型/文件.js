/* PROTOTYPE — 文件（来源.js 里 look 是「文件」的）：自己拖进来的 PDF 和 MD。列表一行一个文件：左边类型角标（PDF / MD），文件名、一句话摘要、大小、页数、什么时候加的；
   工具栏上能换「按添加时间 / 按文件名」排（排序按钮只放图标，后面那个图标是现在怎么排，点一下换成另一种）。详情：MD 照 Obsidian 的写法排成阅读页（MD排版.js），够宽时左边有目录（和知识库同一套）；PDF 一页一页往下看，真拖进来的 PDF 用系统的预览直接显示 */
(function () {
  const { h, put, go, ago, toast } = window.HM;
  const SORTS = [['time', '按添加时间', '新的在上', 'clock'], ['name', '按文件名', 'A 到 Z，中文按拼音', 'az']];   // 叫法、怎么排、按钮上表示它的图标
  let sortBy = 'time';   // 换了排法，各个文件列表（全部、分类、废纸篓）都跟着换
  const byName = (a, b) => a.file.localeCompare(b.file, 'zh-Hans-CN', { numeric: true });
  const mark = (t, q) => HM.tweet ? HM.tweet.mark(t, q) : t;
  const badge = (it, big) => h('span', { class: 'fl-badge ' + it.ext.toLowerCase() + (big ? ' big' : '') }, it.ext);
  const pages = it => it.pageCount ? it.pageCount + ' 页' : null;
  const sameName = (it, doc) => ((doc && doc.title) || it.title) === it.file.replace(/\.[^.]+$/, '');
  const cats = it => it.cats.map(cid => S.C.categories.find(c => c.id === cid)).filter(Boolean);
  const notes = (it, ws) => [cats(it).map(c => h('button', { class: 'tw-note', onclick: e => { e.stopPropagation(); go(ws, ['分类', c.id]); } }, '#' + c.name)),
    it.kb ? h('button', { class: 'tw-note', onclick: e => { e.stopPropagation(); go('知识库', [], { d: it.kb }); } }, icon('book', 'md'), '已入库') : null];

  // MD 都有目录：第一项是文档标题（点了回到最上面），后面是各节和节里的小标题；没有小标题的文档，目录里就只有标题
  const tocOf = (it, d) => { if (!it.md) return []; d = d || HM.md(it.md); return [{ t: d.title || it.title, id: HM.toc.TITLE, lv: 1 }, ...d.toc]; };

  // —— PDF：一页一页；样例只排了前几页的字，真拖进来的用系统的预览
  const pdf = it => it.url ? h('iframe', { class: 'pdf-frame', src: it.url, title: it.file })
    : h('div', { class: 'pdf-pages' }, (it.pages || []).map((p, i) => h('div', { class: 'pdf-page' }, h('div', { class: 'pdf-h' }, p[0]), p.slice(1).map(t => h('p', {}, t)), h('div', { class: 'pdf-no' }, `${i + 1} / ${it.pageCount}`))),
      it.pageCount > (it.pages || []).length ? h('div', { class: 'pdf-more' }, `后面还有 ${it.pageCount - it.pages.length} 页`) : null);

  function makeFiles({ n: WSN, id: SRC, word, how }) {
    const filters = new Map();
    let view = null;
    function row(it, q) {
      return h('article', { class: 'ar fr' + (S.sel.ids.has(it.id) ? ' sel' : '') + (SH.current() === it.id ? ' open' : ''), dataset: { id: it.id },
        onclick: e => ACT.rowClick(e, it.id), oncontextmenu: e => ACT.contextMenu(e, it.id) },
        badge(it),
        h('div', { class: 'grow' },
          h('div', { class: 'ar-title' }, mark(it.file, q)),
          it.summary ? h('div', { class: 'ar-sum' }, mark(it.summary, q)) : null,
          h('div', { class: 'ar-meta' }, HM.facts([it.size, pages(it), '添加于 ' + ago(it.saved)]), it.starred ? h('span', { class: 'tw-star' }, icon('starFill', 'sm')) : null,
            notes(it, WSN), h('span', { class: 'grow' }), h('div', { class: 'ar-acts' }, ACT.buttons(it.id, { size: 'md' })))));
    }
    // 排法按钮只放图标：前面上下两个箭头说明这是排序，后面那个是现在怎么排（时钟：按添加时间；A 在上 Z 在下：按文件名），点一下换成另一种，悬停写全。
    // 原来写着字，侧栏收着、带返回按钮时工具栏挤，字被挤成三行。列表重画时按钮跟着换了一个，用键盘按的，焦点放回新的上面
    const sortBtn = () => {
      const [, label, how, ic] = SORTS.find(([k]) => k === sortBy), next = SORTS.find(([k]) => k !== sortBy), tip = `${label}排，${how} · 点一下改${next[1]}`;
      return SH.cap(h('button', { class: 'cap-btn fl-sort', title: tip, 'aria-label': tip, onclick: e => {
        e.stopPropagation(); sortBy = next[0]; SH.refilter();
        if (!e.detail) { const b = document.querySelector('.tb-list .fl-sort'); if (b) b.focus(); }
      } }, icon('sort', 'md'), icon(ic, 'md', 'fl-sort-now')));
    };

    function list(el, path, api) {
      api.column({ w: 760 });
      const sc = HM.cardScope(SRC, WSN, path, word, '全部' + word);
      const filter = filters.get(sc.key) || '全部';
      let items = S.query(SRC, { ...sc.scope, filter });
      if (sortBy === 'name') items = items.slice().sort(byName);
      const seg = path[0] === '废纸篓' ? null : api.segmented([['全部', '全部'], ['未读', '未读'], ['星标', '星标'], ['已入库', '已入库']], filter, f => { filters.set(sc.key, f); SH.refilter(); });
      api.toolbar({ t: sc.title, n: items.length, r: [seg, sortBtn(), HM.search.button()] });
      api.setOrder(items.map(i => i.id));
      view = { scope: sc.scope, ids: new Set(items.map(i => i.id)) };
      const trash = path[0] === '废纸篓';
      put(el, items.length ? [trash ? ACT.trashNote() : null, h('div', { class: 'ar-list' }, items.map(it => row(it, sc.q)))]
        : path[0] === '分类' && filter === '全部' && !sc.q ? HM.catEmpty(WSN, path[1])
        : h('div', { class: 'empty' }, h('div', { class: 'empty-ic' }, icon(trash ? 'trash' : sc.q ? 'search' : 'doc', 'xl')),
          h('div', { class: 'empty-t' }, trash ? '废纸篓是空的' : sc.q ? `没有包含「${sc.q}」的${word}` : filter !== '全部' ? `没有${filter}的${word}` : `这里还没有${word}`),
          h('div', { class: 'empty-s' }, trash ? '移到废纸篓的内容会在这里，随时可以放回。' : sc.q ? '换个词试试，或者搜文件名里的字。' : how)));
    }
    function onItems(ids) {
      if (!view || SH.st.ws !== WSN) return;
      const belongs = it => !!it && it.source === SRC && HM.cardBelongs(view.scope, it);
      if (!ids || ids.some(id => view.ids.has(id) !== belongs(S.item(id)))) return SH.refreshList();   // 有文件进出：重画（新拖进来的、移进废纸篓的）
      ids.forEach(id => { const old = SH.rowEl(id); if (old) old.replaceWith(row(S.item(id), '')); });
    }

    // —— 详情：头上是角标、标题、文件名和大小；MD 排成阅读页（有目录），PDF 一页一页
    const tags = it => h('div', { class: 'fl-tags' }, notes(it, WSN));
    function detail(el, id) {
      const it = S.item(id), doc = it.md ? HM.md(it.md) : null;
      const head = [h('div', { class: 'fl-head', id: 'sec-' + HM.toc.TITLE }, badge(it, true), h('div', { class: 'grow' }, h('h1', { class: 'fl-title' }, (doc && doc.title) || it.title),
          h('div', { class: 'fl-facts' }, HM.facts([sameName(it, doc) ? null : it.file, it.size, pages(it), '添加于 ' + HM.date(it.saved)])))),   // 标题就是文件名时不再写一遍
        h('div', { class: 'fl-tags-slot' }, tags(it)),
        it.summary && !doc ? h('div', { class: 'en-abstract' }, h('div', { class: 'en-abstract-label' }, '一句话看懂'), h('p', {}, it.summary)) : null];   // MD 的正文自己就从摘要说起，不再另放一块
      if (!doc) return put(el, h('article', { class: 'fl-doc' }, head, pdf(it)));
      put(el, h('div', { class: 'entry-wrap' }, h('div', { class: 'entry-grid' + (HM.toc.shown() ? '' : ' toc-off') }, HM.toc.column(tocOf(it, doc)),
        h('article', { class: 'entry' }, head, doc.body))));
    }
    return {
      src: SRC, paper: true, autoOpen: true, detailKind: 'read',
      scope(el, path) { this._scope = HM.scopeColumn(el, { ws: WSN, src: SRC, path }); },
      scopeUpdate(path) { this._scope && this._scope.update(path); },
      list, onItems, detail,
      reveal: id => { const el = SH.rowEl(id); el && el.scrollIntoView({ block: 'nearest' }); },
      detailUpdate: id => { const slot = document.querySelector('.detail-box .fl-tags-slot'), it = S.item(id); if (slot && it) put(slot, tags(it)); },
      detailActions: id => { const it = S.item(id); return [it.md ? HM.toc.button(SH.capBtn, tocOf(it)) : null, ...ACT.buttons(id, { size: 'lg', cap: true })].filter(Boolean); },
    };
  }
  S.SOURCES.filter(x => x.look === '文件').forEach(x => { window.WS[x.n] = makeFiles(x); });
})();
