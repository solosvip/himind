/* PROTOTYPE — 小红书、Instagram（来源.js 里 look 是「图文」的）：瀑布流（按新到旧从左到右放，每张放进当前最短的那一列）；详情打开让位时，卡片和面板同步滑到新位置。
   详情在右侧：图片轮播（← → 切图，触控板左右轻扫也行）和作者、标题、正文、评论；不够宽时图在上、字在下，够宽时左右排（图在左，字在右、自己滑） */
(function () {
  const { h, put, go, avatar, ago, num, toast } = window.HM;

  const mark = (t, q) => { if (!q) return t; const i = t.toLowerCase().indexOf(q.toLowerCase()); return i < 0 ? t : [t.slice(0, i), h('mark', {}, t.slice(i, i + q.length)), mark(t.slice(i + q.length), q)]; };
  const cats = it => it.cats.map(cid => S.C.categories.find(c => c.id === cid)).filter(Boolean);
  // 卡片底下一行安静的附注：分类、已入库
  const notes = it => (it.cats.length || it.kb) ? h('div', { class: 'card-notes' }, cats(it).map(c => h('span', {}, '#' + c.name)), it.kb ? h('span', { class: 'card-kb' }, icon('book', 12), '已入库') : null) : null;
  const starBtn = it => h('button', { class: 'card-star' + (it.starred ? ' on' : ''), title: it.starred ? '取消标星 S' : '标星 S', dataset: { act: 'star' }, onclick: e => { e.stopPropagation(); ACT.star([it.id], e.currentTarget); } }, icon(it.starred ? 'starFill' : 'star', 15));

  // —— 让位：列表区的宽度要变时（详情打开或关闭、侧栏收起），先按「变完之后」的宽度排好，
  //    再用 MO.flip 让卡片和面板用同一条曲线一起滑过去；窗口大小变化等宽度稳定后再排（视频页也用这一套）
  HM.cardFlow = function (scroller, root, relayout) {
    let quiet = 0, t = 0;
    const target = () => {
      const win = SH.win, mode = win.dataset.detail;
      if (mode === 'full') return null;
      const w = SH.listWidthTarget();
      return w == null ? null : w - (scroller.offsetWidth - scroller.clientWidth);
    };
    const alive = () => { if (root.isConnected) return true; stop(); return false; };
    const mo = new MutationObserver(() => {
      // 拖窗口边缘时外壳每一帧都在改宽度（带 no-anim），这时不逐帧排，等宽度停下来由下面的 ResizeObserver 排一次
      if (!alive() || SH.win.classList.contains('no-anim')) return;
      const w = target(); if (w == null || w < 240) return;
      quiet = performance.now() + MO.t('layout') + 140;
      relayout(w, true);
    });
    mo.observe(SH.win, { attributes: true, attributeFilter: ['data-detail', 'data-scope', 'style'] });
    const settle = () => { if (alive()) relayout(scroller.clientWidth, true); };
    const ro = new ResizeObserver(() => { clearTimeout(t); t = setTimeout(settle, Math.max(70, quiet - performance.now() + 30)); });
    ro.observe(scroller);
    function stop() { mo.disconnect(); ro.disconnect(); clearTimeout(t); }
    return { stop };
  };

  // —— 卡片
  function card(it, q, ws) {
    const a = S.authorInfo(it), first = it.images[0] || { w: 3, h: 4, src: '' };
    const ratio = Math.max(.75, Math.min(4 / 3, first.w / first.h));
    return h('article', { class: 'xn', dataset: { id: it.id, key: it.id }, onclick: e => ACT.rowClick(e, it.id), oncontextmenu: e => ACT.contextMenu(e, it.id) },
      h('div', { class: 'xn-img', style: { aspectRatio: String(ratio) } },
        h('img', { src: first.src, alt: '', loading: 'lazy', decoding: 'async', draggable: 'false' }),
        it.images.length > 1 ? h('span', { class: 'xn-count' }, `1/${it.images.length}`) : null,
        starBtn(it)),
      h('div', { class: 'xn-title' }, h('span', { class: 'xn-title-t' }, mark(it.title, q))),
      h('div', { class: 'xn-meta' }, avatar(a, 'xs'),
        h('span', { class: 'xn-author', onclick: e => { e.stopPropagation(); go(ws, ['作者', a.key]); } }, mark(a.name, q)),
        h('span', { class: 'xn-likes' }, icon('like', 13), num(it.likes))),
      notes(it));
  }
  // 标星、分类变化时原地改这一张，不重画（标星的小弹跳才看得到）
  function patch(el, it) {
    const sb = el.querySelector('.card-star');
    if (sb) { sb.classList.toggle('on', it.starred); sb.title = it.starred ? '取消标星 S' : '标星 S'; sb.querySelector('.ic').replaceWith(icon(it.starred ? 'starFill' : 'star', 15)); }
    const old = el.querySelector('.card-notes'), n = notes(it);
    if (old && n) old.replaceWith(n); else if (old) old.remove(); else if (n) el.append(n);
    return !!old !== !!n;
  }

  // —— 瀑布流：列宽在 220–280 之间，按宽度算列数
  function masonry(box, cards) {
    let sig = '';
    return function relayout(w, anim) {
      const gap = 16, vgap = 24, pad = 28, top = HM.cssPx('--sel-plate-pad', box);   // 第一排上面只留托盘多出的那一圈：外面一层已经留了 --list-top，托盘顶边和一行一行的列表对齐
      const inner = Math.max(220, w - pad * 2);
      let cols = Math.max(1, Math.round((inner + gap) / (250 + gap)));
      let colW = (inner - gap * (cols - 1)) / cols;
      while (colW > 280) { cols++; colW = (inner - gap * (cols - 1)) / cols; }
      while (colW < 220 && cols > 1) { cols--; colW = (inner - gap * (cols - 1)) / cols; }
      // 列宽不取整：几列刚好铺满，左右两边留白一样
      const next = `${cols}:${colW}:${cards.length}`;
      if (next === sig && !relayout.force) return;
      relayout.force = false;
      const apply = () => {
        cards.forEach(c => { c.style.width = colW + 'px'; });
        const hs = cards.map(c => c.offsetHeight);
        const colH = new Array(cols).fill(top);
        cards.forEach((c, i) => {
          let k = 0; for (let j = 1; j < cols; j++) if (colH[j] < colH[k] - .5) k = j;
          c.style.left = pad + k * (colW + gap) + 'px'; c.style.top = colH[k] + 'px';
          colH[k] += hs[i] + vgap;
        });
        box.style.height = Math.max(0, ...colH) + 'px';
      };
      if (anim && sig && !MO.reduced()) MO.flip(() => cards, apply); else apply();
      sig = next;
    };
  }

  function emptyState(path, q, filter, { word, how }) {
    const trash = path[0] === '废纸篓';
    return h('div', { class: 'empty' }, h('div', { class: 'empty-ic' }, icon(trash ? 'trash' : q ? 'search' : 'inbox', 24)),
      h('div', { class: 'empty-t' }, trash ? '废纸篓是空的' : q ? `没有包含「${q}」的${word}` : filter !== '全部' ? `没有${filter}的${word}` : `这里还没有${word}`),
      h('div', { class: 'empty-s' }, trash ? '移到废纸篓的内容会在这里，随时可以放回。' : q ? '换个词试试，或者搜作者的名字。' : path[0] === '分类' ? `把${word}拖到左边的这个分类上，或者右键选「放进分类」。` : how));
  }
  // 作者页顶上一小块：头像、名字、条数、去主页（视频页共用）。条数写在这里、不写在工具栏；跟着筛选变：全部时是收藏了几条，切到未读、星标、已入库时是那一类有几条（n）
  HM.cardAuthorHead = (a, list, word, platform, filter, n) => h('section', { class: 'card-author no-marquee', dataset: { authorHead: '' } }, avatar(a, 'lg'),
    h('div', { class: 'grow' }, h('div', { class: 'card-author-name' }, a.name), h('div', { class: 'card-author-sub' }, h('b', {}, String(n)), filter === '全部' ? word : filter, list[0] ? ' · 最近收藏于 ' + ago(list[0].saved) : '')),
    h('button', { class: 'btn', onclick: () => toast(`会用浏览器打开${platform}主页`, { ic: 'external' }) }, `打开${platform}主页`, icon('external', 14)));

  // 列表的范围、标题和筛选（视频页共用）
  HM.cardScope = function (src, ws, path, word, allTitle) {
    const key = path.join('/') || '全部';
    let scope = { scope: 'all' }, title = allTitle, q = '';
    if (path[0] === '分类') { const c = S.C.categories.find(x => x.id === path[1]); scope = { scope: 'cat', id: path[1] }; title = c ? c.name : '分类已删除'; }
    if (path[0] === '作者') { scope = { scope: 'author', id: path[1] }; title = (S.authorsOf(src).find(a => a.key === path[1]) || {}).name || '作者'; }
    if (path[0] === '废纸篓') { scope = { scope: 'trash' }; title = '废纸篓'; }
    if (path[0] === '搜索') { const c = HM.search.read(); q = c.q; scope = { scope: 'all', ...HM.search.query(c) }; title = HM.search.title(c); }
    return { key, scope, title, q };
  };
  HM.cardBelongs = (sc, it) => !it ? false : sc.scope === 'trash' ? it.trashed : !it.trashed && (sc.scope !== 'cat' || it.cats.includes(sc.id)) && (sc.scope !== 'author' || it.author === sc.id);

  // —— 详情：图片轮播 + 作者、标题、正文、评论
  // 第一张图的比例定图那一块的形状（样式里的 --r）：竖的最高 3:4，横的最矮 4:3，再长再扁的图整张放进去、露出浅灰底
  const ratioOf = it => { const f = it.images[0] || { w: 3, h: 4 }; return Math.max(.75, Math.min(4 / 3, f.w / f.h)); };
  function carousel(it) {
    const imgs = it.images.length ? it.images : [{ src: '', w: 3, h: 4 }];
    const ratio = ratioOf(it);
    let i = 0;
    const track = h('div', { class: 'xd-track' }, imgs.map(m => { const r = m.w / m.h; return h('div', { class: 'xd-slide' }, h('img', { src: m.src, alt: '', draggable: 'false', class: Math.abs(r - ratio) / ratio > .08 ? 'contain' : '' })); }));
    const dots = imgs.length > 1 ? h('div', { class: 'xd-dots' }, imgs.map((_, k) => h('i', { class: k === 0 ? 'on' : '' }))) : null;
    const count = imgs.length > 1 ? h('span', { class: 'xd-count' }, `1/${imgs.length}`) : null;
    // 换到第 n 张：到头就停在那一张，不绕回（第一张往前、最后一张往后都不动），两头的箭头藏起来
    const ends = () => { frame.classList.toggle('at-first', i === 0); frame.classList.toggle('at-last', i === imgs.length - 1); };
    const goTo = n => {
      const prev = i; i = Math.max(0, Math.min(imgs.length - 1, n));
      if (i === prev) return;
      MO.animate(track, [{ transform: `translateX(${-prev * 100}%)` }, { transform: `translateX(${-i * 100}%)` }], { d: 'layout', ease: 'layout' });
      track.style.transform = `translateX(${-i * 100}%)`;
      dots && dots.querySelectorAll('i').forEach((d, k) => d.classList.toggle('on', k === i));
      if (count) count.textContent = `${i + 1}/${imgs.length}`;
      ends();
    };
    const frame = h('div', { class: 'xd-frame' }, track, count,
      imgs.length > 1 ? [h('button', { class: 'xd-nav l', title: '上一张 ←', onclick: () => goTo(i - 1) }, icon('back', 18)), h('button', { class: 'xd-nav r', title: '下一张 →', onclick: () => goTo(i + 1) }, icon('forward', 18))] : null);
    ends();
    // 触控板左右轻扫换图：一次划动只换一张。一次划动 = 手指在板上 + 抬手后系统接着送的惯性（常常一两秒），换过一张这一次就用掉了，剩下的都吞掉；
    // 下一次从这两种时候算起：停下 0.16 秒没有新的（和两指横划返回前进一样）；或者惯性弱到最猛时的三分之一以下，又一下子猛了三倍——手指又划了一下，往回划也算。
    // 一次划动开头就已经是第一张往前、最后一张往后：这一整次交给两指横划返回前进；划着划着到头了不交（不然手指没停、惯性就把页面翻走了）
    let acc = 0, last = 0, own = false, used = false, peak = 0, low = 0;
    frame.addEventListener('wheel', e => {
      if (imgs.length < 2 || Math.abs(e.deltaX) <= Math.abs(e.deltaY)) return;
      const now = performance.now(), d = Math.abs(e.deltaX), n = i + Math.sign(e.deltaX), fits = n >= 0 && n < imgs.length;
      const fresh = now - last > 160, again = used && low < peak / 3 && d > low * 3 && d >= 8;
      last = now;
      if (fresh) own = fits;
      if ((fresh || again) && fits) { used = false; acc = 0; }
      if (!own) return;
      e.preventDefault();
      if (used) { peak = Math.max(peak, d); low = Math.min(low, d); return; }
      acc += e.deltaX;
      if (Math.abs(acc) > 60) { goTo(i + Math.sign(acc)); used = true; peak = low = d; }
    }, { passive: false });
    const box = h('div', { class: 'xd-media' }, frame, dots);
    box.goTo = d => goTo(i + d);
    return box;
  }
  // 评论（收藏时存下的）：作者自己回的标「作者」
  function comments(it, a) {
    const list = it.comments || [];
    if (!list.length) return null;
    return h('section', { class: 'xd-cmts' }, h('div', { class: 'xd-cmts-h' }, `共 ${list.length} 条评论`), list.map(c => { const who = c.self ? a : c;
      return h('div', { class: 'xd-cmt' }, avatar(who, 'md'), h('div', { class: 'grow' },
        h('div', { class: 'xd-cmt-name' }, who.name, c.self ? h('span', { class: 'self-badge' }, '作者') : null),
        h('div', { class: 'xd-cmt-text selectable' }, c.text),
        h('div', { class: 'xd-cmt-meta' }, h('span', {}, c.time), h('span', { class: 'xd-likes' }, icon('like', 13), num(c.like))))); }));
  }
  // 详情宽得下「图一栏 + 字一栏 + 两边留白」（样式里的 --note-wide-w）就左右排，宽不下就图在上、字在下；铺满、拖分隔线、拖窗口时跟着换
  function sideBySide(el, art) {
    const fit = () => art.classList.toggle('side', el.clientWidth >= (HM.cssPx('--note-wide-w', art) || Infinity));
    const ro = new ResizeObserver(() => { if (!art.isConnected) return ro.disconnect(); fit(); });
    ro.observe(el);
  }

  // 每个「图文」来源一份：列表、详情都按它的叫法（笔记、帖子）和收进来的说法
  function makeWall(s) {
    const SRC = s.id, WSN = s.n, word = s.word;
    const filters = new Map();
    let view = null;

    function list(el, path, api) {
      if (view && view.flow) view.flow.stop();
      const sc = HM.cardScope(SRC, WSN, path, word, '全部' + word);
      const filter = filters.get(sc.key) || '全部';
      const items = S.query(SRC, { ...sc.scope, filter });
      const seg = path[0] === '废纸篓' ? null : api.segmented([['全部', '全部'], ['未读', '未读'], ['星标', '星标'], ['已入库', '已入库']], filter, f => { filters.set(sc.key, f); SH.refilter(); });
      const author = path[0] === '作者' ? S.authorsOf(SRC).find(x => x.key === path[1]) : null;
      // 作者页：工具栏不写条数（作者卡里有）；头像和名字等作者卡滚上去以后才淡入
      api.toolbar({ t: author ? [avatar(author, 'sm'), h('span', { class: 'ell' }, author.name)] : sc.title, n: author ? '' : items.length, r: [seg, HM.search.button()] });
      api.setOrder(items.map(i => i.id));
      const head = author ? HM.cardAuthorHead(author, S.query(SRC, { scope: 'author', id: path[1] }), word, WSN, filter, items.length) : path[0] === '废纸篓' && items.length ? HM.trashNote() : null;
      if (!items.length) { view = null; return put(el, head, path[0] === '分类' && filter === '全部' && !sc.q ? HM.catEmpty(WSN, path[1]) : emptyState(path, sc.q, filter, s)); }
      const cards = items.map(it => card(it, sc.q, WSN));
      const box = h('div', { class: 'xm' }, cards);
      const root = h('div', { class: 'xm-wrap' }, head, box);
      put(el, root);
      const relayout = masonry(box, cards);
      relayout(el.clientWidth, false);
      view = { path, sc: sc.scope, ids: new Set(items.map(i => i.id)), root, box, cards, relayout, flow: HM.cardFlow(el, root, relayout) };
    }

    function onItems(ids) {
      if (!view || !view.root.isConnected) return;
      const structural = !ids || !ids.length || ids.some(id => view.ids.has(id) !== HM.cardBelongs(view.sc, S.item(id)));
      if (structural) {
        // 有卡片进出：重画后让剩下的卡片从原位置滑到新位置
        MO.flip(() => [...SH.listScroll.querySelectorAll('.xn')], () => SH.refreshList());   // 外壳重画时把眼前那张钉在原处
        return;
      }
      let grew = false;
      ids.forEach(id => { const el = view.box.querySelector(`.xn[data-id="${CSS.escape(id)}"]`); if (el) grew = patch(el, S.item(id)) || grew; });
      if (grew) { view.relayout.force = true; view.relayout(SH.listScroll.clientWidth, true); }
    }

    function detailMeta(it) {
      return h('div', { class: 'xd-meta' }, h('span', {}, `收藏于 ${+it.saved.slice(5, 7)}月${+it.saved.slice(8, 10)}日 ${it.saved.slice(11, 16)}`), h('span', { class: 'xd-likes' }, icon('like', 14), num(it.likes)),
        cats(it).map(c => h('button', { class: 'xd-cat', onclick: () => go(WSN, ['分类', c.id]) }, '#' + c.name)),
        it.kb ? h('button', { class: 'xd-cat', onclick: () => go('知识库', [], { d: it.kb }) }, icon('book', 12), '已入库') : null);
    }
    function detail(el, id) {
      const it = S.item(id), a = S.authorInfo(it);
      const toAuthor = () => go(WSN, ['作者', a.key]);
      const text = (it.text || '').split(/(#[^\s#]+)/g).map(p => p.startsWith('#') ? h('span', { class: 'xd-topic' }, p) : p);
      const art = h('article', { class: 'xd', style: { '--r': ratioOf(it).toFixed(4) } }, carousel(it),
        h('div', { class: 'xd-side' },
          h('div', { class: 'xd-author', dataset: { authorHead: '' } }, h('button', { class: 'xd-av', onclick: toAuthor }, avatar(a, 'md')), h('button', { class: 'xd-name', onclick: toAuthor }, a.name), h('span', { class: 'grow' }),
            h('button', { class: 'btn sm', onclick: () => toast(`会用浏览器打开这条${s.label}`, { ic: 'external' }) }, `打开原${word}`, icon('external', 13))),
          h('h1', { class: 'xd-title' }, it.title),
          h('div', { class: 'xd-text selectable' }, text),
          h('div', { class: 'xd-meta-slot' }, detailMeta(it)),
          comments(it, a)));
      put(el, art);
      sideBySide(el, art);
    }
    function detailUpdate(id) { const slot = document.querySelector('.detail-box .xd-meta-slot'), it = S.item(id); if (slot && it) put(slot, detailMeta(it)); }
    return {
      src: SRC, autoOpen: true, detailKind: 'media',
      scope(el, path) { this._scope = HM.scopeColumn(el, { ws: WSN, src: SRC, path }); },
      scopeUpdate(path) { this._scope && this._scope.update(path); },
      list, onItems, reveal: HM.cardReveal, detail, detailUpdate,
      detailTitle: id => { const it = S.item(id); if (!it) return ''; const a = S.authorInfo(it); return [avatar(a, 'sm'), h('span', { class: 'ell' }, a.name)]; },
    };
  }

  // 详情打开时，← → 换图（输入框里打字时不管）
  document.addEventListener('keydown', e => {
    if ((S.source((S.item(SH.current()) || {}).source) || {}).look !== '图文' || !SH.isOpen() || e.metaKey || e.ctrlKey || e.altKey) return;   // 看的是图文（小红书、Instagram）就行（也可能是从搜索结果里打开的）
    if (e.target.closest && e.target.closest('input, textarea, [contenteditable]')) return;
    if (document.querySelector('.menu, .popover, .sheet-wrap, .palette-wrap, .qv')) return;
    if (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
    const m = document.querySelector('.detail-box .xd-media'); if (!m) return;
    e.preventDefault(); m.goTo(e.key === 'ArrowRight' ? 1 : -1);
  });

  // 键盘上下移动时，把那张卡片露出来：往上时托盘的顶边停在第一条的位置（列表滚动区的 scroll-padding-top），往下时露出整张
  HM.cardReveal = id => {
    const el = SH.rowEl(id); if (!el) return;
    const sc = SH.listScroll, b = el.getBoundingClientRect(), r = sc.getBoundingClientRect();
    const top = r.top + HM.cssPx('scroll-padding-top', sc) + HM.cssPx('--sel-plate-pad', el);
    if (b.top < top) sc.scrollTo({ top: sc.scrollTop + b.top - top, behavior: 'smooth' });
    else if (b.bottom > r.bottom - 12) sc.scrollTo({ top: sc.scrollTop + b.bottom - r.bottom + 20, behavior: 'smooth' });
  };

  S.SOURCES.filter(x => x.look === '图文').forEach(x => { window.WS[x.n] = makeWall(x); });
})();
