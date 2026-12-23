/* PROTOTYPE — 知识库：独立于收藏。范围栏是 10 个分类（可展开看条目）和 4 种条目类型；条目在右侧打开，详情够宽时文章左边是目录（目录.js）。
   条目的「来源」能跳回原文；分类也是拖放落点——把收藏拖到某个分类上，就带着这个分类开始入库 */
(function () {
  const { h, put, go, toast, menu } = window.HM;
  const K = S.K;
  const open = new Set(['方法与框架']);
  const TYPE_IC = { 深度参考: 'doc', 产品档案: 'cloud', 概念档案: 'spark', 'GitHub 项目档案': 'folder' };
  const SRC_WS = id => S.source(id).n;   // 来源编号 → 侧栏里的名字
  let scopeApi = null, adding = false;

  function scope(el, path) {
    const list = h('div', { class: 'scope-list' });
    // 展开按钮放在行尾，图标列和文字列才能和别的行对齐
    const row = (key, label, lead, count, onclick, extra = {}) => h('div', { class: 'scope-row ' + (extra.cls || ''), dataset: Object.assign({ key }, extra.drop ? { drop: extra.drop } : {}, extra.sort ? { sort: extra.sort } : {}), onclick }, h('span', { class: 'scope-lead' }, lead), h('span', { class: 'scope-label' }, label), count != null && count !== '' ? h('span', { class: 'scope-count' }, count) : null, extra.tog || null);
    function draw() {
      put(list,
        row('', '全部条目', icon('library', 'md'), K.entries.length, () => go('知识库')),
        h('div', { class: 'scope-sec' }, h('span', { class: 'grow' }, '分类'), h('button', { class: 'scope-sec-btn', title: '新建分类', onclick: () => { adding = true; draw(); } }, icon('plus', 'md'))),
        K.dirs.map(d => {
          const es = K.entries.filter(e => e.dir === d), ex = open.has(d);
          return [row('分类/' + d, d, icon('folder', 'md'), es.length || '', () => go('知识库', ['分类', d]), { drop: 'kb:' + d, sort: d, cls: 'kb-dir' + (ex ? ' expanded' : ''),
            tog: h('button', { class: 'tree-tog' + (ex ? ' open' : ''), disabled: !es.length, onclick: e => { e.stopPropagation(); ex ? open.delete(d) : open.add(d); draw(); } }, icon('chevronR', 'sm')) }),
            ex ? h('div', { class: 'tree-kids' }, es.map(e => h('div', { class: 'scope-row leaf', dataset: { key: '@' + e.id }, onclick: () => SH.open(e.id) }, h('span', { class: 'scope-label' }, e.title)))) : null];
        }),
        adding ? h('input', { class: 'scope-edit', placeholder: '分类名称，回车保存', onkeydown: e => { if (e.key === 'Enter' && e.target.value.trim()) { K.dirs.push(e.target.value.trim()); adding = false; draw(); } if (e.key === 'Escape') { adding = false; draw(); } } }) : null,
        h('div', { class: 'scope-sec' }, h('span', { class: 'grow' }, '条目类型')),
        K.types.map(t => row('类型/' + t, t, icon(TYPE_IC[t], 'md'), K.entries.filter(e => e.type === t).length || '', () => go('知识库', ['类型', t]))));
      update(path);
      const ed = list.querySelector('.scope-edit'); if (ed) setTimeout(() => ed.focus());
    }
    function update(p) {
      const key = p[0] === '搜索' ? '#' : p.join('/');
      const cur = SH.current();
      list.querySelectorAll('.scope-row').forEach(r => r.classList.toggle('on', r.dataset.key === key || (r.dataset.key === '@' + cur)));
    }
    put(el, list);   // 搜知识库用工具栏上的放大镜（搜索面板.js），这里不另放一个
    draw();
    // 分类按住那一行直接拖就能换位置（拖动排序.js）；展开着的分类连着下面的条目一起挪
    HM.sortable(list, { blocks: () => list.querySelector('.scope-edit') ? [] : [...list.querySelectorAll('[data-sort]')].map(el => ({ els: el.nextElementSibling && el.nextElementSibling.classList.contains('tree-kids') ? [el, el.nextElementSibling] : [el] })), onDrop: (a, b) => S.moveDir(a, b) });
    scopeApi = { update, draw };
  }

  const typeBadge = t => h('span', { class: 'tag kb-type' }, icon(TYPE_IC[t], 'sm'), t);
  function list(el, path, api) {
    let es = [...K.entries], title = '全部条目';
    if (path[0] === '分类') { es = es.filter(e => e.dir === path[1]); title = path[1]; }
    if (path[0] === '类型') { es = es.filter(e => e.type === path[1]); title = path[1]; }
    if (path[0] === '搜索') { const c = HM.search.read(), k = c.q.toLowerCase(), t = HM.search.range(c.time); es = es.filter(e => (e.title + e.abstract + e.tags.join(' ')).toLowerCase().includes(k) && (!c.time || (e.date >= t.since && e.date < t.until))); title = HM.search.title(c); }
    es.sort((a, b) => b.date.localeCompare(a.date));
    api.column({ w: 760 });
    api.toolbar({ t: title, n: es.length, r: HM.search.button() });
    api.setOrder(es.map(e => e.id));
    put(el, es.length ? h('div', { class: 'kb-list' }, es.map(e => h('article', { class: 'kb-row' + (SH.current() === e.id ? ' open' : ''), dataset: { id: e.id }, onclick: ev => { if (ev.metaKey || ev.shiftKey) return ACT.rowClick(ev, e.id); S.select(e.id, 'single', SH.order); SH.open(e.id); } },
      h('div', { class: 'kb-row-top' }, typeBadge(e.type), h('span', {}, e.dir), h('span', { class: 'grow' }), h('span', {}, '收录于 ' + HM.date(e.date))),
      h('div', { class: 'kb-row-title' }, e.title),
      h('div', { class: 'kb-row-abs' }, e.abstract),
      h('div', { class: 'kb-row-foot' }, e.tags.map(t => h('span', {}, '#' + t)), e.source ? h('span', { class: 'kb-src' }, icon('link', 'sm'), '来源：' + e.source.label) : null))))
      : h('div', { class: 'empty' }, h('div', { class: 'empty-ic' }, icon('library', 'xl')), h('div', { class: 'empty-t' }, '这个分类还没有条目'), h('div', { class: 'empty-s' }, '在任意收藏上点「进知识库」，或者把收藏拖到左边这个分类上，AI 判断归到这里时就会出现。')));
  }

  function sectionEl(s) {
    const id = 'sec-' + s.title;
    if (s.kind === 'table') return h('section', { class: 'en-sec', id }, h('h2', {}, s.title), h('table', { class: 'en-table' + (s.head ? '' : ' kv') }, s.head ? h('thead', {}, h('tr', {}, s.head.map(x => h('th', {}, x)))) : null, h('tbody', {}, s.rows.map(r => h('tr', {}, r.map(c => h('td', {}, c)))))));
    if (s.kind === 'callout') return h('section', { class: 'en-sec', id }, h('div', { class: 'en-callout ' + s.variant }, h('div', { class: 'en-callout-title' }, icon({ tip: 'spark', warning: 'info', success: 'check', example: 'book' }[s.variant], 'md'), s.title), h('p', {}, s.text)));
    if (s.kind === 'list') return h('section', { class: 'en-sec', id }, h('h2', {}, s.title), h('ul', { class: 'en-list' }, s.items.map(x => h('li', {}, x))));
    if (s.kind === 'code') return h('section', { class: 'en-sec', id }, h('h2', {}, s.title), h('div', { class: 'en-code' }, h('pre', {}, s.text), h('button', { class: 'btn sm', onclick: () => toast('已复制提示词', { ic: 'copy' }) }, icon('copy', 'md'), '复制')));
    return h('section', { class: 'en-sec', id }, h('h2', {}, s.title), s.paras.map(([k, t]) => k === 'h' ? h('h3', { id: `sec-${s.title}/${t}` }, t) : k === 'quote' ? h('blockquote', { class: 'en-quote' }, t) : h('p', {}, t)));
  }
  function entryBody(e) {
    const src = e.source && S.item(e.source.item);
    return [
      h('div', { class: 'en-top' }, typeBadge(e.type), h('span', {}, e.dir), h('span', {}, `收录于 ${HM.date(e.date)}`), e.updated !== e.date ? h('span', {}, `更新于 ${HM.date(e.updated)}`) : null),
      h('h1', { class: 'en-title' }, e.title),
      h('div', { class: 'en-tags' }, e.tags.map(t => h('span', {}, '#' + t))),
      e.source ? h('button', { class: 'en-source', onclick: () => src && go(SRC_WS(src.source), [], { d: src.id }) }, icon('link', 'md'), h('span', {}, '来源：', h('b', {}, e.source.label)), h('span', { class: 'muted' }, '回到原文'), icon('chevronR', 'md')) : null,
      h('div', { class: 'en-abstract', id: 'sec-摘要' }, h('div', { class: 'en-abstract-label' }, '摘要'), h('p', {}, e.abstract)),
      e.sections.map(sectionEl),
      h('section', { class: 'en-sec', id: 'sec-认知时间线' }, h('h2', {}, '认知时间线'), h('table', { class: 'en-table' }, h('thead', {}, h('tr', {}, h('th', {}, '日期'), h('th', {}, '变化'))), h('tbody', {}, e.timeline.map(([d, t]) => h('tr', {}, h('td', {}, HM.date(d)), h('td', {}, t)))))),
      h('section', { class: 'en-sec', id: 'sec-相关' }, h('h2', {}, '相关'),
        e.related.length ? h('div', { class: 'en-related' }, e.related.map(rid => { const r = S.entry(rid); return r ? h('div', { class: 'en-rel', onclick: () => SH.open(r.id) }, typeBadge(r.type), h('span', { class: 'grow' }, r.title), icon('chevronR', 'md')) : null; }))
          : h('p', { class: 'muted' }, '还没有相关条目。入库时 AI 会提出候选，你同意的才会加进来。'))];
  }
  // 目录两级：每一节，和节里的小标题
  const tocOf = e => [{ t: '摘要' }, ...e.sections.flatMap(s => [{ t: s.title }, ...(s.paras || []).filter(([k]) => k === 'h').map(([, t]) => ({ t, id: `${s.title}/${t}`, lv: 2 }))]), { t: '认知时间线' }, { t: '相关' }]
    .map(x => ({ id: x.t, lv: 1, ...x }));
  function detail(el, id) {
    const e = S.entry(id);
    put(el, h('div', { class: 'entry-wrap' }, h('div', { class: 'entry-grid' + (HM.toc.shown() ? '' : ' toc-off') }, HM.toc.column(tocOf(e)), h('article', { class: 'entry' }, entryBody(e)))));
    scopeApi && scopeApi.update(HM.route().path);
  }

  window.WS.知识库 = {
    paper: true, autoOpen: true, detailKind: 'read',
    scope, scopeUpdate: p => scopeApi && scopeApi.update(p),
    list, detail, hasDetail: id => !!S.entry(id),
    detailTitle: id => { const e = S.entry(id); return e ? [icon(TYPE_IC[e.type], 'md'), h('span', { class: 'ell' }, e.dir)] : ''; },
    detailActions: id => { const e = S.entry(id); const cb = SH.capBtn; return [HM.toc.button(cb, tocOf(e)),
      cb('copy', '复制条目路径给 AI', b => { toast('已复制条目路径，粘贴给 AI 就能读', { ic: 'copy' }); }), e.source ? cb('link', '回到原文', () => { const s = S.item(e.source.item); s && go(SRC_WS(s.source), [], { d: s.id }); }) : null].filter(Boolean); },
    detailMore: (b, id) => menu(b, [{ label: '让 AI 按最新原文重新编译', icon: 'spark', onClick: () => toast('会让 AI 按最新原文重新编译这一条', { ic: 'spark' }) }, { label: '在访达中显示', icon: 'folder', onClick: () => toast('会在访达里打开条目所在的文件夹', { ic: 'folder' }) }], { width: 240, align: 'end' }),
    entryBody, typeBadge,
  };
  // 开着的条目没了（比如撤销了刚才的入库）：详情关掉，不留着一个已经不存在的条目
  S.on('kb', () => { if (SH.st.ws === '知识库') { scopeApi && scopeApi.draw(); SH.refreshList(); if (SH.current() && !S.entry(SH.current())) SH.close(); } });
})();
