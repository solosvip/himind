/* PROTOTYPE — 视频（来源.js 里 look 是「视频」的：抖音、哔哩哔哩、YouTube，和自己拖进来的视频文件）：封面网格（列宽固定在 240–300，不随窗口大幅跳；抖音是竖屏，列窄一些、封面竖着）；详情打开让位时卡片平滑挪到新位置。
   详情：播放区（平台的视频放官方的嵌入播放器，本机的文件直接播）、标题、简介、文字稿（点一句跳到那里）。本机的文件没有作者，写文件类型、大小 */
(function () {
  const { h, put, go, avatar, ago, toast } = window.HM;

  const mark = (t, q) => { if (!q) return t; const i = t.toLowerCase().indexOf(q.toLowerCase()); return i < 0 ? t : [t.slice(0, i), h('mark', {}, t.slice(i, i + q.length)), mark(t.slice(i + q.length), q)]; };
  const cats = it => it.cats.map(cid => S.C.categories.find(c => c.id === cid)).filter(Boolean);
  const notes = it => (it.cats.length || it.kb) ? h('div', { class: 'card-notes' }, cats(it).map(c => h('span', {}, '#' + c.name)), it.kb ? h('span', { class: 'card-kb' }, icon('book', 'sm'), '已入库') : null) : null;
  const starBtn = it => h('button', { class: 'card-star' + (it.starred ? ' on' : ''), title: it.starred ? '取消标星 S' : '标星 S', dataset: { act: 'star' }, onclick: e => { e.stopPropagation(); ACT.star([it.id], e.currentTarget); } }, icon(it.starred ? 'starFill' : 'star', 'md'));
  const metaText = (it, a) => S.source(it.source).local ? `${it.ext} · ${it.size} · ${ago(it.saved)}` : `${a.name} · ${ago(it.saved)}`;

  // 往下滚时播放区停在顶上（工具栏下面）不走，好边看文字稿边点着跳：滚多少缩多少，最矮缩到看得见的高度的一半；宽按视频的比例一起缩、居中，
  // 两边是页面的白底，文字稿从它下面滚过。下面垫一块和缩掉的一样高的空白，后面的字不跟着往上跳；还没滚时就是原来的样子（铺满这一栏、高按比例）。
  // 这一栏多宽量垫块（它和正文一样宽；停住那层左右多盖了一截，量它会偏宽）。
  // 换一条详情时撤掉上一条的监听（各个视频来源共用这一个）
  let pinned = null;
  function pinPlayer(stage, pad, sc) {
    if (pinned) pinned.abort();
    const ctl = pinned = new AbortController(), player = stage.firstChild;
    const size = () => {
      if (!stage.isConnected) return ctl.abort();
      const [a, b] = getComputedStyle(player).getPropertyValue('--r').split('/').map(Number), ratio = a && b ? a / b : 16 / 9;
      // fill：铺满这一栏的宽时的高；rest：没滚时的高——竖屏铺满宽会比窗口还高，最高到看得见的高度减去给标题留的一截
      const vis = sc.clientHeight - HM.cssPx('padding-top', sc), fill = pad.clientWidth / ratio, rest = Math.min(fill, vis - HM.cssPx('--vd-title-room'));
      const low = Math.min(rest, vis / 2), now = Math.max(low, rest - sc.scrollTop);
      if (now > fill - .5) { player.style.removeProperty('--vd-w'); player.style.removeProperty('--vd-h'); pad.style.height = ''; return; }
      player.style.setProperty('--vd-w', now * ratio + 'px'); player.style.setProperty('--vd-h', now + 'px'); pad.style.height = rest - now + 'px';
    };
    sc.addEventListener('scroll', size, { passive: true, signal: ctl.signal });
    const v = player.querySelector('video'); if (v) v.addEventListener('loadedmetadata', size, { signal: ctl.signal });   // 真拖进来的视频读出画面比例以后重算
    const ro = new ResizeObserver(size); ro.observe(sc); ctl.signal.addEventListener('abort', () => ro.disconnect());   // 窗口、铺满、侧栏一变，这一栏的宽跟着变
  }

  function card(it, q) {
    const a = S.authorInfo(it);
    return h('article', { class: 'vc', dataset: { id: it.id, key: it.id }, onclick: e => ACT.rowClick(e, it.id), oncontextmenu: e => ACT.contextMenu(e, it.id) },
      h('div', { class: 'vc-cover' },
        h('img', { src: it.cover.src, alt: '', loading: 'lazy', decoding: 'async', draggable: 'false' }),
        h('span', { class: 'vc-play' }, icon('play', 'lg')),
        h('span', { class: 'vc-dur' }, it.dur),
        starBtn(it)),
      h('div', { class: 'vc-title' }, h('span', { class: 'vc-title-t' }, mark(it.title, q))),
      h('div', { class: 'vc-meta' }, mark(metaText(it, a), q)),
      notes(it));
  }
  function patch(el, it) {
    const sb = el.querySelector('.card-star');
    if (sb) { sb.classList.toggle('on', it.starred); sb.title = it.starred ? '取消标星 S' : '标星 S'; sb.querySelector('.ic').replaceWith(icon(it.starred ? 'starFill' : 'star', 'md')); }
    const old = el.querySelector('.card-notes'), n = notes(it);
    if (old && n) old.replaceWith(n); else if (old) old.remove(); else if (n) el.append(n);
  }

  // 网格：列宽固定在 240–300（竖屏 170–210），列数随宽度增减；列数变了就让卡片从原位置滑到新位置
  function grid(box, tall) {
    let sig = '';
    const [lo, hi] = tall ? [170, 210] : [240, 300];
    return function relayout(w, anim) {
      const gap = 16, pad = 28;
      const inner = Math.max(lo, w - pad * 2);
      let cols = Math.max(1, Math.ceil((inner + gap) / (hi + gap)));
      let colW = (inner - gap * (cols - 1)) / cols;
      if (colW < lo && cols > 1) { cols--; colW = Math.min(hi, (inner - gap * (cols - 1)) / cols); }
      colW = Math.floor(colW);
      const next = `${cols}:${colW}`;
      if (next === sig) return;
      // 列宽不取整：几列刚好铺满，左右两边留白一样
      const apply = () => { box.style.gridTemplateColumns = `repeat(${cols}, minmax(0, 1fr))`; };
      if (anim && sig && !MO.reduced()) MO.flip(() => [...box.children], apply); else apply();
      sig = next;
    };
  }

  // 每个「视频」来源一份：叫法、收进来的说法、竖屏不竖屏看 来源.js
  function makeVideos(s) {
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
      const head = author ? HM.cardAuthorHead(author, S.query(SRC, { scope: 'author', id: path[1] }), word, WSN, filter, items.length) : path[0] === '废纸篓' && items.length ? ACT.trashNote() : null;
      if (!items.length) {
        view = null;
        const trash = path[0] === '废纸篓';
        if (path[0] === '分类' && filter === '全部' && !sc.q) return put(el, head, HM.catEmpty(WSN, path[1]));
        return put(el, head, h('div', { class: 'empty' }, h('div', { class: 'empty-ic' }, icon(trash ? 'trash' : sc.q ? 'search' : s.ic, 'xl')),
          h('div', { class: 'empty-t' }, trash ? '废纸篓是空的' : sc.q ? `没有包含「${sc.q}」的${word}` : filter !== '全部' ? `没有${filter}的${word}` : `这里还没有${word}`),
          h('div', { class: 'empty-s' }, trash ? '移到废纸篓的内容会在这里，随时可以放回。' : sc.q ? '换个词试试，或者搜作者的名字。' : path[0] === '分类' ? `把${word}拖到左边的这个分类上，或者右键选「放进分类」。` : s.how)));
      }
      const box = h('div', { class: 'vg' + (s.tall ? ' tall' : '') }, items.map(it => card(it, sc.q)));
      const root = h('div', { class: 'vg-wrap' }, head, box);
      put(el, root);
      const relayout = grid(box, s.tall);
      relayout(el.clientWidth, false);
      view = { sc: sc.scope, ids: new Set(items.map(i => i.id)), root, box, relayout, flow: HM.cardFlow(el, root, relayout) };
    }

    function onItems(ids) {
      if (!view || !view.root.isConnected) return;
      const structural = !ids || !ids.length || ids.some(id => view.ids.has(id) !== HM.cardBelongs(view.sc, S.item(id)));
      if (structural) {
        MO.flip(() => [...SH.listScroll.querySelectorAll('.vc')], () => SH.refreshList());   // 外壳重画时把眼前那张钉在原处
        return;
      }
      ids.forEach(id => { const el = view.box.querySelector(`.vc[data-id="${CSS.escape(id)}"]`); if (el) patch(el, S.item(id)); });
    }

    // —— 详情
    function detailMeta(it) {
      return h('div', { class: 'vd-tags' }, cats(it).map(c => h('button', { class: 'xd-cat', onclick: () => go(WSN, ['分类', c.id]) }, '#' + c.name)),
        it.kb ? h('button', { class: 'xd-cat', onclick: () => go('知识库', [], { d: it.kb }) }, icon('book', 'sm'), '已入库') : null);
    }
    function detail(el, id, api) {
      const it = S.item(id), a = S.authorInfo(it), platform = WSN, day = HM.date(it.saved);
      const toAuthor = () => go(WSN, ['作者', a.key]);
      // 真拖进来的视频（有 url）直接用系统的播放器播，播放区按视频自己的比例（收进来时读过就直接用，没读完的等视频自己读出来）；样例文件和平台视频点了说正式版怎么播
      const fit = e => { const v = e.currentTarget; if (v.videoWidth) v.parentElement.style.setProperty('--r', `${v.videoWidth} / ${v.videoHeight}`); };
      const player = it.url ? h('div', { class: 'vd-player live', style: { '--r': it.ratio } }, h('video', { src: it.url, controls: true, preload: 'metadata', onloadedmetadata: fit }))
        : h('div', { class: 'vd-player' + (s.tall ? ' tall' : ''), title: '点击播放', onclick: () => toast(s.local ? '正式版直接用系统的播放器播这个文件' : HM.pangu(`这里放${platform}官方的嵌入播放器，直接在线播放`), { ic: 'play' }) },
          h('img', { src: it.cover.src, alt: '', draggable: 'false' }),
          h('span', { class: 'vd-play' }, icon('play', 'xl')),
          h('span', { class: 'vd-src' }, s.local ? '本机文件' : `${platform} · 在线播放`),
          h('span', { class: 'vc-dur vd-dur' }, it.dur));
      const stage = h('div', { class: 'vd-stage', dataset: { pinned: '' } }, player), pad = h('div', { class: 'vd-pad' });   // data-pinned：外壳认得它，作者那一行钻到它底下，工具栏就写上作者
      put(el, h('article', { class: 'vd' }, stage, pad,
        h('h1', { class: 'vd-title' }, it.title),
        s.local ? h('div', { class: 'vd-meta' }, avatar(a, 'xs'), HM.facts([it.ext, it.size, it.dur && '时长 ' + it.dur, '添加于 ' + day]))   // 文件名就是上面的标题，不再写一遍
          : h('div', { class: 'vd-meta', dataset: { authorHead: '' } }, h('button', { class: 'xd-av', onclick: toAuthor }, avatar(a, 'xs')), h('button', { class: 'xd-name sm', onclick: toAuthor }, a.name),
            HM.facts(['', platform, '收藏于 ' + day, '时长 ' + it.dur])),
        h('div', { class: 'vd-tags-slot' }, detailMeta(it)),
        it.summary ? h('p', { class: 'vd-sum selectable' }, it.summary) : null,
        h('section', { class: 'vd-trans' }, h('h2', {}, '文字稿'),
          it.transcript && it.transcript.length
            ? it.transcript.map(l => h('div', { class: 'vd-line', title: '跳到视频的这个位置', onclick: () => toast(`跳到视频 ${l.t}`, { ic: 'play' }) }, h('span', { class: 'vd-t' }, l.t), h('span', { class: 'vd-x selectable' }, l.text)))
            : h('div', { class: 'vd-callout' }, h('div', { class: 'grow' }, h('div', { class: 'vd-callout-t' }, '没有文字稿'), h('div', { class: 'vd-callout-s' }, s.local ? '没有开启本地语音识别，这个视频里说的话还搜不到。' : '没有开启本地语音识别，这条只保存了标题和简介。')),
              h('button', { class: 'btn sm', onclick: () => go('设置', ['本地模型']) }, '去开启')))));
      if (api && api.detailScroller) pinPlayer(stage, pad, api.detailScroller);
    }
    function detailUpdate(id) { const slot = document.querySelector('.detail-box .vd-tags-slot'), it = S.item(id); if (slot && it) put(slot, detailMeta(it)); }

    return {
      src: SRC, autoOpen: true, detailKind: 'media',
      scope(el, path) { this._scope = HM.scopeColumn(el, { ws: WSN, src: SRC, path }); },
      scopeUpdate(path) { this._scope && this._scope.update(path); },
      list, onItems, reveal: id => HM.cardReveal(id), detail, detailUpdate,
      // 工具栏上的作者等作者那一行滚上去才出来；自己拖进来的视频没有作者，工具栏不写标题（文件名详情里就有）
      detailTitle: id => { const it = S.item(id); if (!it || s.local) return ''; const a = S.authorInfo(it); return [avatar(a, 'sm'), h('span', { class: 'ell' }, a.name)]; },
    };
  }
  S.SOURCES.filter(x => x.look === '视频').forEach(x => { window.WS[x.n] = makeVideos(x); });
})();
