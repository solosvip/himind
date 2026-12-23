/* PROTOTYPE — X（推特）：信息流（照 X 的版式，一条接一条、不插日期行，只画看得见的部分）、作者页、搜索、废纸篓；图片照 X 的网格，点开像「快速查看」一样从缩略图放大 */
(function () {
  const { h, put, go, avatar, ago, num, dayKey, dayLabel, monthLabel, toast } = window.HM;
  const C = S.C;
  const WSN = S.source('tweet').n;   // 侧栏里叫什么（来源.js），地址也用它
  const A = handle => ({ key: handle, ...C.authors[handle] });
  const filters = new Map();
  let vl = null, view = null;
  // —— 分段装数据：列表一次只装 WIN 条（平均每条约 300 像素，约 90 万像素高，离浏览器约 3355 万像素的上限很远）。
  //    往下或往上滚到离这一段的边不到 EDGE 条时，往那个方向接着装 MOVE 条、另一头卸掉同样多，画面不跳；
  //    时间轴、上下键、⌘K 要去的那条不在这一段里时，先装以它为中心的一段再过去。
  //    正式版这一段由本机数据库按时间分页查出来，这里用内存里的整张数组模拟
  const WIN = 3000, EDGE = 600, MOVE = 1000;
  let all = [], ws = 0, we = 0, winKey = '';
  const windows = new Map();

  // —— 正文：链接、@、#话题 用 X 的链接蓝（来源原色只出现在内容内部）；搜索时高亮命中的词
  function richText(text, q) {
    const parts = text.split(/(#[^\s#，。]+|@\w+|https?:\/\/\S+)/g);
    return parts.map(p => /^(#|@|http)/.test(p) ? h('span', { class: 'x-link' }, p) : mark(p, q));
  }
  function mark(t, q) {
    if (!q) return t;
    const i = t.toLowerCase().indexOf(q.toLowerCase());
    return i < 0 ? t : [t.slice(0, i), h('mark', {}, t.slice(i, i + q.length)), mark(t.slice(i + q.length), q)];
  }

  // —— 图片：多张照 X 的网格；单张铺满这一栏，竖图最高到 9:16，再高就上下各裁一点（点开看全图）。
  //    详情里不裁：每张都铺满宽度、按原比例整张显示，多张就一张接一张往下排
  function media(imgs, big) {
    if (!imgs || !imgs.length) return null;
    const cell = (m, i, style) => h('div', { class: 'tw-media-cell', style, onclick: e => viewer(imgs, i, e.currentTarget) }, h('img', { src: m.src, alt: m.label || '', loading: 'lazy', decoding: 'async' }));
    if (big) return h('div', { class: 'tw-media tw-media-stack', onclick: e => e.stopPropagation() }, imgs.map((m, i) => cell(m, i, { aspectRatio: `${m.w} / ${m.h}` })));
    const n = Math.min(imgs.length, 4), one = n === 1 ? imgs[0] : null;
    const style = one ? { aspectRatio: String(Math.max(one.w / one.h, 9 / 16)) } : null;
    return h('div', { class: `tw-media n${n}`, style, onclick: e => e.stopPropagation() }, imgs.slice(0, 4).map((m, i) => cell(m, i)));
  }
  // 看大图：从缩略图的位置放大出来，关闭时缩回去。背后压暗并糊掉（和系统的快速查看一样），窗口里的字和按钮不透出来跟图抢
  const dim = on => on ? { backgroundColor: MO.css('--c-viewer'), backdropFilter: MO.css('--glass-blur') } : { backgroundColor: 'transparent', backdropFilter: 'saturate(100%) blur(0px)' };
  function viewer(imgs, i, from) {
    // 大图按原图的比例要长边 1600 的那一份（竖的小红书图不被裁成横的）
    const big = s => s.replace(/\/(\d+)\/(\d+)$/, (_, w, h) => { const k = 1600 / Math.max(w, h); return `/${Math.round(w * k)}/${Math.round(h * k)}`; });
    const img = h('img', { class: 'qv-img', src: big(imgs[i].src) });
    const count = h('span', { class: 'qv-count' });
    const show = d => { i = (i + d + imgs.length) % imgs.length; img.src = big(imgs[i].src); count.textContent = imgs.length > 1 ? `${i + 1} / ${imgs.length}` : ''; MO.animate(img, [{ opacity: .4, transform: `translateX(${d * 24}px)` }, { opacity: 1, transform: 'none' }], { d: 'control', ease: 'out' }); };
    const close = () => {
      document.removeEventListener('keydown', key, true);
      const r = from && from.isConnected ? from.getBoundingClientRect() : null, b = img.getBoundingClientRect();
      MO.animate(wrap, [dim(true), dim(false)], { d: 'control', ease: 'out', fill: 'forwards' });
      (r ? MO.animate(img, [{ transform: 'none' }, { transform: `translate(${r.left + r.width / 2 - (b.left + b.width / 2)}px, ${r.top + r.height / 2 - (b.top + b.height / 2)}px) scale(${r.width / b.width})`, opacity: .6 }], { d: 'control', ease: 'layout', fill: 'forwards' })
        : MO.animate(img, [{ opacity: 1 }, { opacity: 0 }], { d: 'fast', fill: 'forwards' })).finished.then(() => wrap.remove());
      bar.remove();
    };
    const key = e => { e.stopPropagation(); if (e.key === 'Escape' || e.key === ' ') { e.preventDefault(); close(); } if (e.key === 'ArrowRight') show(1); if (e.key === 'ArrowLeft') show(-1); };
    const bar = h('div', { class: 'qv-bar' }, count,
      h('button', { class: 'qv-btn', title: '下载原尺寸', onclick: e => HM.menu(e.currentTarget, [{ head: '下载原尺寸图片' }, { label: 'WebP', shortcut: '体积小', onClick: () => toast('已下载 WebP', { ic: 'download' }) }, { label: 'PNG', shortcut: '到处都能用', onClick: () => toast('已转成 PNG 并下载', { ic: 'download' }) }], { width: 200, align: 'end' }) }, icon('download', 'lg')),
      h('button', { class: 'qv-btn', title: '关闭 Esc', onclick: close }, icon('close', 'lg')));
    const wrap = h('div', { class: 'qv', onclick: e => { if (e.target === wrap) close(); } }, img,
      imgs.length > 1 ? [h('button', { class: 'qv-nav l', onclick: () => show(-1) }, icon('back', 'lg')), h('button', { class: 'qv-nav r', onclick: () => show(1) }, icon('forward', 'lg'))] : null, bar);
    SH.win.append(wrap);   // 放在窗口里、压在窗口按钮底下：看大图时红黄绿照样在（和照片 App 一样），不被盖掉
    count.textContent = imgs.length > 1 ? `${i + 1} / ${imgs.length}` : '';
    document.addEventListener('keydown', key, true);
    MO.animate(wrap, [dim(false), dim(true)], { d: 'layout', ease: 'out', fill: 'forwards' });
    img.onerror = () => { const box = h('div', { class: 'qv-fail' }, icon('views', 'xl'), h('b', {}, '这张图没加载出来'), h('span', {}, '原图存在资料库里，可能是网络问题'), h('button', { class: 'btn sm', onclick: () => { img.src = img.src.split('?')[0] + '?retry=' + Date.now(); box.replaceWith(img); } }, icon('retry', 'md'), '重试')); img.replaceWith(box); };
    requestAnimationFrame(() => {
      const r = from.getBoundingClientRect(), b = img.getBoundingClientRect();
      if (!b.width) return;
      MO.animate(img, [{ transform: `translate(${r.left + r.width / 2 - (b.left + b.width / 2)}px, ${r.top + r.height / 2 - (b.top + b.height / 2)}px) scale(${r.width / b.width})`, borderRadius: '16px' }, { transform: 'none', borderRadius: '12px' }], { d: 'layout', ease: 'layout' });
    });
  }

  // —— 一条推文
  function notes(it) {
    const selfN = it.replies.filter(r => r.self).length;
    const cats = it.cats.map(cid => C.categories.find(x => x.id === cid)).filter(Boolean);
    if (!it.kb && !cats.length && !selfN) return null;
    return h('div', { class: 'tw-notes', onclick: e => e.stopPropagation() },
      cats.map(c => h('button', { class: 'tw-note', onclick: () => go(WSN, ['分类', c.id]) }, '#' + c.name)),
      selfN ? h('button', { class: 'tw-note', onclick: () => SH.open(it.id) }, icon('reply', 'md'), `作者补充 ${selfN} 条`) : null,
      it.kb ? h('button', { class: 'tw-note', onclick: () => go('知识库', [], { d: it.kb }) }, icon('book', 'md'), '已入库') : null);
  }
  function actionBar(it) {
    const s = it.stats || {};
    const stat = (ic, n, t) => h('span', { class: 'tw-stat', title: t }, icon(ic, 'md'), n != null ? h('span', {}, num(n)) : null);
    return h('div', { class: 'tw-actions' },
      h('div', { class: 'tw-stats', title: '收藏时原推文的互动数' }, stat('reply', s.reply, '回复'), stat('repost', s.repost, '转帖'), stat('like', s.like, '喜欢'), stat('views', s.view, '查看')),
      h('div', { class: 'tw-mine' }, ACT.buttons(it.id, { size: 'md' })));
  }
  function procMark(it) {
    if (it.proc === 'running') return h('span', { class: 'proc-dot running', title: 'AI 正在整理这条' });
    if (it.proc === 'failed') return h('button', { class: 'proc-fail', title: '评论区抓取失败，点击重试', onclick: e => { e.stopPropagation(); ACT.retry([it.id]); } }, h('span', { class: 'proc-dot failed' }), '重试');
    return null;
  }
  function tweetRow(it, q) {
    const a = A(it.author);
    const toAuthor = e => { e.stopPropagation(); go(WSN, ['作者', a.key]); };
    const long = it.text.length > 260;
    const text = h('div', { class: 'tw-text selectable' + (long ? ' clamp' : '') }, richText(it.text, q));
    const row = h('article', { class: 'tw' + (S.sel.ids.has(it.id) ? ' sel' : '') + (SH.current() === it.id ? ' open' : ''), dataset: { id: it.id },
      onclick: e => ACT.rowClick(e, it.id), oncontextmenu: e => ACT.contextMenu(e, it.id) },
      h('div', { class: 'tw-avatar drag-handle', onclick: toAuthor }, avatar(a, 'md')),
      h('div', { class: 'tw-body' },
        h('div', { class: 'tw-head' },
          h('span', { class: 'tw-name', onclick: toAuthor }, mark(a.name, q)), h('span', { class: 'tw-meta' }, '@', mark(a.handle, q), ` · ${ago(it.published)}`),
          it.starred ? h('span', { class: 'tw-star', title: '已标星' }, icon('starFill', 'md')) : null,
          h('span', { class: 'grow drag-handle' }), procMark(it),
          h('button', { class: 'btn-row tw-more', title: '更多', onclick: e => { e.stopPropagation(); ACT.moreMenu(e.currentTarget, ACT.targets(it.id)); } }, icon('more', 'lg'))),
        text,
        long ? h('button', { class: 'tw-showmore', onclick: e => { e.stopPropagation(); const full = text.scrollHeight; text.classList.remove('clamp'); e.currentTarget.remove(); MO.animate(text, [{ maxHeight: '192px', overflow: 'hidden' }, { maxHeight: full + 'px', overflow: 'hidden' }], { d: 'layout', ease: 'layout' }).finished.then(() => vl && vl.measure()); } }, '显示更多') : null,
        media(it.images),
        notes(it),
        actionBar(it)));
    return row;
  }
  const estimate = (r, w) => {
    const it = r.it, cw = Math.max(260, Math.min(w, 600) - 108);
    const lines = it.text.split('\n').reduce((n, p) => n + Math.max(1, Math.ceil(p.length * 15 / cw)), 0);
    const img = it.images.length ? (it.images.length === 1 ? cw * Math.min(it.images[0].h / it.images[0].w, 16 / 9) : cw * 9 / 16) + 12 : 0;
    return 100 + Math.min(lines, 8) * 24 + img + (it.cats.length || it.kb ? 26 : 0);
  };

  // —— 列表：一条接一条，不插「今天」「昨天」这类日期行（每条自带时间，滚动时顶上浮出日期，找某天用右边的时间轴）；作者页和搜索在最上面加一块
  // idx：这一行在整张列表里的位置（分段装的时候用来判断离边多远、属于时间轴的哪一段）
  const rowsOf = (list, a = 0, b = list.length) => list.slice(a, b).map((it, j) => ({ key: it.id, it, idx: a + j }));
  function setWindow(start, { keepView = true } = {}) {
    start = Math.max(0, Math.min(start, all.length - WIN));
    if (start === ws) return;
    ws = start; we = Math.min(all.length, ws + WIN); windows.set(winKey, ws);
    vl.replaceRows(rowsOf(all, ws, we), { keepView, header: ws === 0 });
  }
  // 滚到离这一段的边不远了，往那个方向接着装
  function slide() {
    if (!vl || all.length <= WIN) return;
    const r = vl.rows[vl.indexAt(SH.listScroll.scrollTop + 52)]; if (!r) return;
    if (r.idx - ws < EDGE && ws > 0) setWindow(ws - MOVE);
    else if (we - r.idx < EDGE && we < all.length) setWindow(ws + MOVE);
  }
  // 要去的那条不在装着的这一段里：先装以它为中心的一段
  const ensure = i => { if (i >= 0 && (i < ws || i >= we)) setWindow(i - WIN / 2, { keepView: false }); };
  // 作者资料。条数属于这个作者，写在这里、不写在工具栏：数字粗、字少；第一项跟着筛选变，
  //    全部时是收藏数，切到未读、星标、已入库时是那一类有几条（n）
  const FILTER_WORD = { 全部: '收藏', 未读: '未读', 星标: '星标', 已入库: '已入库' };
  function profile(a, list, filter, n) {
    return h('section', { class: 'profile', dataset: { authorHead: '' } },
      // 头图：没有、或者加载不出来时，露出垫在下面的「头像放大再模糊」——颜色和头像一致、每个作者都不一样；连头像图都没有的，露出头像的底色
      h('div', { class: 'profile-banner t' + ((a.tone || 0) % 6) },
        a.pic ? h('div', { class: 'profile-banner-blur', style: { backgroundImage: `url("https://picsum.photos/id/${a.pic}/120/120")` } }) : null,
        a.banner ? h('div', { class: 'profile-banner-img', style: { backgroundImage: `url("https://picsum.photos/id/${a.banner}/1200/400")` } }) : null),
      h('div', { class: 'profile-body' },
        h('div', { class: 'profile-avatar' }, avatar(a, 'xl')),
        h('div', { class: 'profile-actions' },
          h('button', { class: 'btn', onclick: () => S.pinAuthor('tweet', a.key, !C.authors[a.key].pinned) || SH.refreshList() }, icon('pin', 'md'), C.authors[a.key].pinned ? '取消置顶' : '置顶'),
          h('button', { class: 'btn', onclick: () => toast('会用浏览器打开作者主页', { ic: 'external' }) }, '打开主页', icon('external', 'md'))),
        h('div', { class: 'profile-name' }, a.name), h('div', { class: 'profile-handle' }, '@' + a.handle),
        h('p', { class: 'profile-bio' }, a.bio),
        h('div', { class: 'profile-stats' }, h('span', {}, h('b', {}, String(n)), FILTER_WORD[filter]),
          filter !== '已入库' ? h('span', {}, h('b', {}, String(list.filter(t => t.kb).length)), '已入库') : null,
          list[0] ? h('span', { class: 'profile-last' }, '最近收藏于 ', ago(list[0].saved)) : null)));
  }
  function searchHead(q) {
    const authors = S.authorsOf('tweet').filter(a => S.matches({ source: 'tweet', author: a.key, text: '' }, q.toLowerCase()) || (a.py || '').startsWith(q.toLowerCase())).sort((x, y) => y.count - x.count).slice(0, 12);
    if (!authors.length) return null;
    return h('section', { class: 'search-authors no-marquee' }, h('div', { class: 'search-h' }, `作者 · ${authors.length}`),
      h('div', { class: 'search-chips' }, authors.map(a => h('button', { class: 'author-chip', onclick: () => go(WSN, ['作者', a.key]) }, avatar(a, 'sm'), h('span', {}, h('b', {}, mark(a.name, q)), h('i', {}, '@' + a.handle)), h('em', {}, a.count)))));
  }

  function list(el, path, api) {
    if (path[0] === '作者' && !path[1]) { vl = null; view = null; api.column({ w: 760 }); return HM.authorDirectory(el, api, 'tweet', WSN); }
    api.column({ w: 600, lane: 24 });
    railSync = null;
    const key = path.join('/') || '全部';
    const filter = filters.get(key) || '全部';
    let scope = { scope: 'all' }, title = '全部推文', header = null, q = '';
    if (path[0] === '分类') { const c = C.categories.find(x => x.id === path[1]); scope = { scope: 'cat', id: path[1] }; title = c ? c.name : '分类已删除'; }
    if (path[0] === '作者') { scope = { scope: 'author', id: path[1] }; title = (C.authors[path[1]] || {}).name || '作者'; }
    if (path[0] === '废纸篓') { scope = { scope: 'trash' }; title = '废纸篓'; }
    if (path[0] === '搜索') { const c = HM.search.read(); q = c.q; scope = { scope: 'all', ...HM.search.query(c) }; title = HM.search.title(c); header = q ? searchHead(q) : null; }   // 搜索的条件（分类、作者）在地址里
    const items = S.query('tweet', { ...scope, filter });
    const author = path[0] === '作者' && C.authors[path[1]] ? A(path[1]) : null;
    if (author) header = profile(author, S.query('tweet', { scope: 'author', id: path[1] }), filter, items.length);
    const seg = path[0] === '废纸篓' ? null : api.segmented([['全部', '全部'], ['未读', '未读'], ['星标', '星标'], ['已入库', '已入库']], filter, f => { filters.set(key, f); SH.refilter(); });
    // 作者页：工具栏不写条数（资料卡里有）；头像和名字等资料卡滚上去以后才淡入（外壳的 watchHead）
    api.toolbar({ t: author ? [avatar(author, 'sm'), h('span', { class: 'ell' }, title)] : title, n: author ? '' : items.length, r: [seg, HM.search.button()] });
    if (path[0] === '废纸篓' && items.length) header = ACT.trashNote();
    api.setOrder(items.map(i => i.id));
    view = { path, scope, q, ids: new Set(items.map(i => i.id)) };
    if (!items.length) {
      vl = null;
      if (path[0] === '分类' && filter === '全部' && !q) return put(el, header, HM.catEmpty(WSN, path[1]));
      return put(el, header, h('div', { class: 'empty' }, h('div', { class: 'empty-ic' }, icon(path[0] === '废纸篓' ? 'trash' : q ? 'search' : 'inbox', 'xl')),
        h('div', { class: 'empty-t' }, path[0] === '废纸篓' ? '废纸篓是空的' : q ? `没有包含「${q}」的推文` : filter !== '全部' ? `没有${filter}的推文` : '这里还没有推文'),
        h('div', { class: 'empty-s' }, path[0] === '废纸篓' ? '移到废纸篓的内容会在这里，随时可以放回。' : q ? '换个词试试，或者搜作者的拼音首字母。' : path[0] === '分类' ? '把推文拖到左边的这个分类上，或者在推文上点分类按钮放进来。' : '在 X 上点 himind 的保存按钮，收藏会出现在这里。')));
    }
    all = items; winKey = key + '|' + filter;
    ws = Math.max(0, Math.min(windows.get(winKey) || 0, all.length - WIN)); we = Math.min(all.length, ws + WIN);
    vl = VList(el, { header, rows: rowsOf(all, ws, we), estimate, render: r => tweetRow(r.it, q) }).mount();
    vl.showHeader(ws === 0);
    vl.onScroll = () => { dateChip(); railSync && railSync(); slide(); };
    scrubber(el);
  }

  // —— 滚动时顶部浮出当前日期
  let chipTimer = 0;
  function dateChip() {
    const pane = SH.listScroll.parentElement;
    let chip = pane.querySelector('.date-chip');
    if (!chip) { chip = h('div', { class: 'date-chip pane-float' }); pane.append(chip); }
    if (!vl) return;
    const [s] = vl.range(); const rows = vl.rows; const sr = SH.listScroll.getBoundingClientRect();
    // 认工具栏下面压着的是哪一条：线划在停靠线下面 4——时间轴跳到某天时，那天第一条的上沿和上一条的下沿都压在停靠线上，正好划在线上会差零点几像素认成上一天
    let day = null;
    for (const el of SH.listScroll.querySelectorAll('.vl-body > *')) { if (el.getBoundingClientRect().bottom > sr.top + vl.edge() + 4) { const r = rows.find(x => x.key === el.dataset.vk); if (r) day = dayKey(r.it.saved); break; } }
    if (!day || SH.listScroll.scrollTop < 200) { chip.classList.remove('on'); return; }
    chip.textContent = dayLabel(day).replace(/ 周.$/, '');
    chip.classList.add('on');
    clearTimeout(chipTimer); chipTimer = setTimeout(() => chip.classList.remove('on'), 1100);
  }
  // —— 时间轴：右边一条 24 宽的窄道，就是这个列表的滚动条（道由 api.column 整页固定留出）。X 的每个列表都有，
  //    至少两根横线时才显示，只有一根时藏起来、道照样留着。一根横线是一段时间：最近 30 天一天一根（按日历日，跨过零点就是两天），更早的一个月一根
  //    （多年放不下时，最早的几年一年一根），两段之间空一格；等间距排，整条在列表高度里上下居中，根数多了从中间往上下长。
  //    平时很淡，「你在这里」那根深一点；鼠标放上去像程序坞一样放大，旁边的胶囊写这一段的时间和条数；
  //    点一下或按住拖，跳到那一段最近的一天；点过以后上下方向键一根一根地跳
  let railSync = null;
  function scrubber(el) {
    const pane = el.parentElement, TB = HM.cssPx('--toolbar-h');
    pane.querySelectorAll('.scrub').forEach(x => x.remove());
    const ticks = h('div', { class: 'scrub-ticks' }), tip = h('span', { class: 'scrub-tip' });
    const bar = h('div', { class: 'scrub no-marquee pane-float', tabindex: '0', 'aria-label': '时间轴：点一下或拖动跳到那一段时间，上下方向键一段一段地跳' }, ticks, tip);
    // PAD：第一根和最后一根之外再多出的可点范围，鼠标从上下滑进来也接得住
    const STEP = 10, MIN = 6, PAD = 16, REST = 6, HERE = 10, MAX = 20, SIGMA = 1.5;
    const iso = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
    const cut = (() => { const d = new Date(HM.NOW); d.setDate(d.getDate() - 29); return iso(d); })();
    let segs = [], ys = [], els = [], step = STEP, sig = '', here = -1, hover = -1, jumped = -1, liveTimer = 0, tipTimer = 0;

    function build() {
      const area = pane.clientHeight - TB - 12 - 20, avail = area - PAD * 2;
      const now = `${all.length}:${all[0] && all[0].id}:${all[all.length - 1] && all[all.length - 1].id}:${area}`;
      if (now === sig) return;
      sig = now;
      // 分段按整张列表算（不是只看装着的那一段）：最近 30 天每天一段，更早的同一个月合成一段；i 是这一段第一条在整张列表里的位置。
      // 正式版由数据库按天、按月数条数（一条分组查询），不用把全部读出来
      segs = [];
      for (let i = 0; i < all.length; i++) {
        const d = dayKey(all[i].saved), day = d >= cut, key = day ? d : d.slice(0, 7), last = segs[segs.length - 1];
        if (!last || last.key !== key) segs.push({ key, kind: day ? 'day' : 'month', i, n: 1 }); else last.n++;
      }
      // 一屏放不下（间距小于 6）时，从最早的一年开始，把整年合成一根
      const units = () => segs.length - 1 + (segs.some(x => x.kind === 'day') && segs.some(x => x.kind !== 'day') ? 1 : 0);
      while (units() * MIN > avail) {
        const years = [...new Set(segs.filter(x => x.kind === 'month').map(x => x.key.slice(0, 4)))].reverse();
        const y = years.find(y => segs.filter(x => x.kind === 'month' && x.key.startsWith(y)).length > 1);
        if (!y) break;
        const group = segs.filter(x => x.kind === 'month' && x.key.startsWith(y)), at = segs.indexOf(group[0]);
        segs = segs.filter(x => !group.includes(x));
        segs.splice(at, 0, { key: y, kind: 'year', i: group[0].i, n: group.reduce((a, x) => a + x.n, 0) });
      }
      // 不到三段时没什么可跳的（作者页只有两条时只剩两根短线，像没画完），藏起来；有轴时才藏系统滚动条
      const on = segs.length > 2;
      bar.hidden = !on; el.classList.toggle('has-rail', on);
      step = Math.max(MIN, Math.min(STEP, avail / Math.max(1, units())));
      let y = PAD;
      ys = segs.map((x, k) => { if (k && x.kind !== 'day' && segs[k - 1].kind === 'day') y += step; const v = y; y += step; return v; });
      const height = (ys.length ? ys[ys.length - 1] : 0) + PAD;
      bar.style.height = height + 'px'; bar.style.top = TB + 12 + Math.max(0, Math.round((area - height) / 2)) + 'px';
      put(ticks, segs.map((x, k) => h('i', { style: { top: ys[k] + 'px' } })));
      els = [...ticks.children]; here = -1; hover = -1;
      sync();
    }
    const label = x => x.kind === 'day' ? dayLabel(x.key).replace(/(\d+)/g, ' $1 ').replace(/\s+/g, ' ').trim()
      : x.kind === 'month' ? `${x.key.slice(0, 4)} 年 ${+x.key.slice(5, 7)} 月` : `${x.key} 年`;
    // 列表顶上那一行属于哪一段
    const current = () => { const r = vl.rows[vl.indexAt(el.scrollTop + vl.edge() + 10)], idx = r ? r.idx : 0; let k = 0; while (k + 1 < segs.length && segs[k + 1].i <= idx) k++; return k; };
    const headOf = k => all[segs[k].i].id;   // 一段的开头＝这一段的第一条推文
    function sync() { const k = current(); if (k === here) return; els[here] && els[here].classList.remove('here'); els[k] && els[k].classList.add('here'); here = k; }
    // 程序坞式放大：离指针越近越长、越深，按高斯曲线衰减（大约影响上下各三根）
    function magnify(y) {
      els.forEach((e, k) => {
        const d = (ys[k] - y) / step, f = Math.exp(-d * d / (2 * SIGMA * SIGMA)), me = k === here;
        e.style.width = Math.max(me ? HERE : REST, REST + (MAX - REST) * f) + 'px';
        e.style.opacity = String(Math.max(me ? .55 : .2, .2 + .8 * f));
      });
    }
    const relax = () => els.forEach(e => { e.style.width = ''; e.style.opacity = ''; });
    const nearest = y => { let k = 0; ys.forEach((v, j) => { if (Math.abs(v - y) < Math.abs(ys[k] - y)) k = j; }); return k; };
    function showTip(k) { if (!segs[k]) return; put(tip, label(segs[k]), h('em', {}, `${segs[k].n} 条`)); tip.style.top = ys[k] + 'px'; clearTimeout(tipTimer); bar.classList.add('tip-on'); }
    const hideTip = (ms = 0) => { clearTimeout(tipTimer); tipTimer = setTimeout(() => { if (bar.matches(':hover') || bar.classList.contains('drag')) return; bar.classList.remove('tip-on'); relax(); }, ms); };
    const yOf = e => e.clientY - bar.getBoundingClientRect().top;
    const jumpTo = k => { if (k === jumped) return; jumped = k; ensure(segs[k].i); vl.scrollToKey(headOf(k), { block: 'start' }); dateChip(); };

    bar.addEventListener('pointerenter', build);
    // 鼠标停在轴上时滚轮照样滚列表
    bar.addEventListener('wheel', e => { e.preventDefault(); el.scrollTop += e.deltaY; }, { passive: false });
    bar.addEventListener('pointermove', e => {
      const y = yOf(e), k = nearest(y);
      magnify(y);
      if (k !== hover) { hover = k; showTip(k); }
      if (bar.classList.contains('drag')) jumpTo(k);
    });
    bar.addEventListener('pointerleave', () => { hover = -1; hideTip(); });
    bar.addEventListener('pointerdown', e => {
      if (e.button !== 0) return;
      e.preventDefault(); bar.focus({ preventScroll: true }); bar.setPointerCapture(e.pointerId); bar.classList.add('drag'); build();
      jumped = -1; const k = nearest(yOf(e)); magnify(yOf(e)); hover = k; showTip(k); jumpTo(k);
      const up = () => { bar.removeEventListener('pointerup', up); bar.removeEventListener('pointercancel', up); bar.classList.remove('drag'); hideTip(); };
      bar.addEventListener('pointerup', up); bar.addEventListener('pointercancel', up);
    });
    bar.addEventListener('keydown', e => {
      if (e.key === 'Escape') { e.stopPropagation(); bar.blur(); return; }
      if (e.key !== 'ArrowUp' && e.key !== 'ArrowDown') return;
      e.preventDefault(); e.stopPropagation(); build();
      // 已经停在这一段开头就往前一段；停在中间就先回到这一段开头
      const k0 = current(), ri = vl.rows.findIndex(r => r.key === headOf(k0)), atStart = ri >= 0 && Math.abs(el.scrollTop - (vl.offsetOf(ri) - vl.edge())) < 4;
      const k = e.key === 'ArrowDown' ? Math.min(segs.length - 1, k0 + 1) : atStart ? Math.max(0, k0 - 1) : k0;
      jumped = -1; jumpTo(k); magnify(ys[k]); showTip(k); hideTip(1200);
    });
    railSync = () => { sync(); clearTimeout(liveTimer); liveTimer = setTimeout(build, 600); };
    pane.append(bar);
    build();
    // 窗口高度变了重新居中（列表重画后这条轴被换掉，观察也随之停止）
    const ro = new ResizeObserver(() => { if (!bar.isConnected) return ro.disconnect(); build(); });
    ro.observe(pane);
  }

  // —— 原型里演示新收藏进来：存进两条推文，AI 整理几秒后完成。新的直接出现在列表最上面，不提示「N 条新收藏」——
  //    内容都是你自己存的，用不着提醒；滚在下面时眼前那条不动（外壳收到新收藏就交给 onItems 重画列表、钉住原来那条）
  function simulateArrival() {
    setTimeout(() => {
      const now = '2026-10-18 10:0';
      const make = (i, author, text, images = []) => ({ id: 'new' + i, source: 'tweet', author, saved: now + (i + 2), published: now + (i + 1), text, images, stats: { reply: 3, repost: 12, like: 96, view: '1.2万' }, cats: [], read: false, starred: false, trashed: false, thread: [], replies: [], kb: null, proc: 'running', path: `~/himind资料库/内容/2026-10-18-new${i}/正文.md` });
      S.addItems([make(1, 'design_meow', '刚做完一套「AI 生成 App 图标」的提示词，统一风格、统一光影，10 秒一张。图在下面。', [{ label: '', src: 'https://picsum.photos/id/96/1200/800', w: 1200, h: 800 }]), make(2, 'zhou_codes', '一句话解释「上下文窗口」：AI 一次能看多少字。窗口越大，你能一次丢给它的资料越多。')]);
      setTimeout(() => { ['new1', 'new2'].forEach(id => { const it = S.item(id); it.proc = 'done'; }); S.emit('items', ['new1', 'new2']); }, 3200);
    }, 26000);
  }
  function onItems(ids) {
    if (!view) return;
    if (!vl) { SH.refreshList(); return; }   // 原来是空列表（比如「没有未读的推文」）：有东西进来就重画
    const belongs = it => !it ? false : view.scope.scope === 'trash' ? it.trashed : !it.trashed && (view.scope.scope !== 'cat' || it.cats.includes(view.scope.id)) && (view.scope.scope !== 'author' || it.author === view.scope.id);
    const structural = ids.some(id => view.ids.has(id) !== belongs(S.item(id)));
    if (structural || !ids || !ids.length) { SH.refreshList(); return; }
    ids.forEach(id => vl.refresh(id));
  }

  window.WS[WSN] = {
    src: 'tweet', autoOpen: true,
    scope(el, path) { this._scope = HM.scopeColumn(el, { ws: WSN, src: 'tweet', path }); },
    scopeUpdate(path) { this._scope && this._scope.update(path); },
    list, onItems,
    reveal: id => { if (!vl) return; ensure(all.findIndex(x => x.id === id)); vl.scrollToKey(id, { block: 'nearest' }); },
    // 回到记下的那一条（外壳回到原位时用）：先装上它所在的那一段，再让它离列表顶部还是原来那么远；
    // 第一次按估的行高摆，画出来量过真实高度后再校正一次
    scrollToId(id, dy) {
      if (!vl) return false;
      const i = all.findIndex(x => x.id === id); if (i < 0) return false;
      ensure(i);
      const ri = vl.rows.findIndex(r => r.key === id); if (ri < 0) return false;
      const sc = SH.listScroll;
      sc.scrollTop = vl.offsetOf(ri) - dy; vl.update({ keep: false });
      const el = sc.querySelector(`[data-id="${CSS.escape(id)}"]`);
      if (el) { sc.scrollTop += el.getBoundingClientRect().top - sc.getBoundingClientRect().top - dy; vl.update(); }
      return true;
    },
    // 查看现在装着整张列表的哪一段（压力测试时在控制台看）
    win: () => ({ 从: ws, 到: we, 共: all.length, 装着的行: vl ? vl.rows.length : 0 }),
    detailKind: 'read', detail: (el, id, api) => HM.tweetDetail(el, id, api),
    detailTitle: id => { const it = S.item(id); if (!it) return ''; const a = A(it.author); return [avatar(a, 'sm'), h('span', { class: 'ell' }, a.name)]; },
    detailUpdate: id => HM.tweetDetailUpdate && HM.tweetDetailUpdate(id),
  };
  HM.tweet = { media, richText, mark, A, viewer };
  simulateArrival();
})();
