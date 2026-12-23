/* PROTOTYPE — 外壳：窗口三层（侧栏 | 列表 | 详情）、地址、工具栏、详情的滑入滑出与让位、侧栏收起。
   侧栏一栏装下全部导航：最上面是搜索（搜全部内容，搜索.js），然后是知识库、收藏的来源列表，下面是选中来源的分类、作者，底部是状态和设置。
   正式版里侧栏、工具栏、菜单由系统提供（标了 data-native），这里是网页仿的；列表和详情是正式版也用网页做的内容 */
(function () {
  const { h, put, route, go, setHome, cssPx } = window.HM;
  const WS = window.WS = {};
  const HOME = S.SOURCES[0].n; setHome(HOME);   // 首页：来源名单里的第一个；地址里没写在看哪一组、写了不认识的，都去这里
  const st = { ws: null, key: null, d: null, scopePref: 'open', full: false, mode: 'none', listUser: null, order: [], scroll: new Map(), tbNormal: {} };

  // —— 窗口骨架：建一次，之后只更新变了的部分
  const win = h('div', { class: 'win', dataset: { detail: 'none', scope: 'open', focus: 'list' } });
  // 窗口按钮只有一份，钉在窗口左上角，侧栏收起展开、详情盖上来退回去、铺满阅读时都不动（和系统一样，按钮不跟着内容跑）；
  // 侧栏收起后列表工具栏左边空出同样宽的一格（room）给它，「显示侧栏」排在它后面
  const traffic = room => h('div', room ? { class: 'traffic room', 'aria-hidden': 'true' } : { class: 'traffic', 'data-native': '窗口按钮' }, h('i'), h('i'), h('i'));
  const capBtn = (ic, title, fn, { on = false, cls = '' } = {}) => h('button', { class: 'cap-btn ' + cls + (on ? ' on' : ''), title, onclick: e => { e.stopPropagation(); fn(e.currentTarget, e); } }, icon(ic, 'lg'));
  const cap = (...btns) => h('div', { class: 'cap' }, btns);

  // 来源列表：竖排、带名字，右边浅灰数字是未读；有哪些来源、什么顺序看 来源.js，只列收过东西的。选中哪个，下面的分类、作者就跟着换。
  // 知识库只有一个，放在收藏上面：收藏的来源越来越多也不会把它挤下去，收藏的来源又和下面的分类、作者挨在一起
  const navRow = (n, ic, drop) => h('div', { class: 'sb-row', dataset: Object.assign({ ws: n }, drop ? { drop } : {}), onclick: () => goSource(n) },
    h('span', { class: 'sb-lead' }, icon(ic, 'md')), h('span', { class: 'sb-label' }, n), h('span', { class: 'sb-count' }));
  const navRows = [navRow('知识库', 'library', 'kb'), ...S.SOURCES.map(x => navRow(x.n, x.ic))];
  const nav = h('div', { class: 'sb-nav' }, navRows[0], h('div', { class: 'sb-sec' }, '收藏'), navRows.slice(1));
  // 点侧栏的来源（⌘数字也是）：正在看某个分类或废纸篓时，换到新来源的同一个分类、废纸篓——分类是各来源共用的，选中了就不动；
  // 作者只属于一个来源，换来源回到全部。再点一下已经选中的来源，回到它的全部
  function goSource(n) {
    const p = route().path; if (n === st.ws && !p.length) return;   // 已经在它的全部了：什么都不变（不然开着的详情会被关掉）
    const keep = n !== st.ws && S.SRC[n] && S.SRC[st.ws] && (p[0] === '分类' && p.length === 2 || p[0] === '废纸篓' && p.length === 1);
    go(n, keep ? p : [], { nav: 'root' });
  }
  function updateNav() {
    navRows.forEach(r => {
      r.classList.toggle('on', r.dataset.ws === st.ws);
      const src = S.SRC[r.dataset.ws], n = src ? S.unreadCount(src) : 0;
      // 还没收过东西的来源不列；收进第一条时这一行出现（正看着它时也留着）
      const off = !!src && r.dataset.ws !== st.ws && !S.collected(src);
      if (r.hidden && !off && r.isConnected) MO.animate(r, [{ opacity: 0, transform: 'translateX(-8px)' }, { opacity: 1, transform: 'none' }], { d: 'layout', ease: 'layout' });
      r.hidden = off;
      r.querySelector('.sb-count').textContent = n ? String(n) : '';   // 条数一律不写千位逗号
      r.title = n ? `${n} 条未读` : '';
    });
  }

  const sbSearch = h('div', { class: 'sb-search' });   // 「搜索全部内容」由 搜索面板.js 放进来
  const scopeInner = h('div', { class: 'sb-scope' });
  const sbFoot = h('div', { class: 'sb-foot' });
  const sb = h('nav', { class: 'sb', 'data-native': '侧栏' }, h('div', { class: 'sb-inner' },
    h('div', { class: 'sb-top' }, h('button', { class: 'btn-row', title: '隐藏侧栏 ⌥⌘S', onclick: () => SH.toggleScope() }, icon('sidebar', 'lg'))),
    sbSearch, nav, scopeInner, sbFoot));
  const stage = h('main', { class: 'stage' });

  function toolbar(kind) {
    // 标题只一行：n 是这个列表有几条，跟在标题后面装进一个浅灰小胶囊（不写千位逗号、不写「条」，0 条不显示）；tip 是标题的悬停说明。
    // 原来条数写在标题下面第二行，和工具栏上的按钮挤在一起显得乱。
    // 只有字的标题包一层：标题这一格是横排的（作者页是头像 + 名字），字直接放进去，挤不下时从字中间切断、出不来「…」
    const left = h('div', { class: 'tb-left' }), title = h('div', { class: 'tb-h' }), count = h('span', { class: 'tb-count count' }), right = h('div', { class: 'tb-right' });
    const el = h('header', { class: 'tb tb-' + kind, 'data-native': '工具栏' }, left, h('div', { class: 'tb-title' }, title, count), h('span', { class: 'grow' }), right);
    const slot = (box, v) => { const arr = [v].flat().filter(Boolean); if (arr.length === box.children.length && arr.every((x, i) => box.children[i] === x)) return; put(box, arr); };
    return { el, left, title, count, right, set({ l, t, n, tip, r }) {
      if (l !== undefined) slot(left, l); if (t !== undefined) put(title, typeof t === 'string' ? h('span', { class: 'ell' }, t) : t); if (r !== undefined) slot(right, r);
      if (n !== undefined) count.textContent = n ? String(n) : '';   // 0 条不显示（下面的空页面已经说了）
      if (tip !== undefined) title.title = tip || '';
    } };
  }
  const listTb = toolbar('list'), detailTb = toolbar('detail');
  // 侧栏收起时，「显示侧栏」挪到列表的工具栏左边、窗口按钮后面（Mac 的做法）
  const sbBack = h('div', { class: 'tb-sbback' }, traffic(true), cap(capBtn('sidebar', '显示侧栏 ⌥⌘S', () => SH.toggleScope())));
  const listScroll = h('div', { class: 'scroller list-scroll' });
  const listPane = h('section', { class: 'pane list-pane' }, listScroll, h('div', { class: 'edge' }), listTb.el);
  const detailBox = h('div', { class: 'detail-box' });
  const detailScroll = h('div', { class: 'scroller detail-scroll bare' }, detailBox);   // 详情不垫白块，字直接写在纸上（样式-纸.css）
  const detailInner = h('div', { class: 'detail-inner' }, detailScroll, h('div', { class: 'edge' }), detailTb.el);
  const detailPane = h('section', { class: 'pane detail-pane' }, detailInner);
  const divider = h('div', { class: 'divider', title: '拖动调整宽度，双击恢复' });
  const scrim = h('div', { class: 'scrim', onclick: () => SH.close() });
  stage.append(listPane, divider, detailPane, scrim);
  // 侧栏收起时浮出来：鼠标在窗口最左边停一下，或者点「显示侧栏」却放不下（开着详情、窗口不够宽）时，侧栏浮在列表上面；
  // 鼠标往右离开它一会儿、点了别处、选了一项、按 Esc 就收回。拖东西时也靠它弹出来（拖放.js）
  const sbEdge = h('div', { class: 'sb-edge' });
  let peekT = 0, hideT = 0, edgeOff = false;
  const busy = () => document.body.classList.contains('dragging') || document.querySelector('.menu, .popover, .sheet-wrap, .palette-wrap');
  sbEdge.addEventListener('pointerenter', () => { if (edgeOff) return; clearTimeout(peekT); peekT = setTimeout(() => SH.peekScope(true), 150); });
  sbEdge.addEventListener('pointerleave', () => { if (!win.dataset.peek) clearTimeout(peekT); });
  // 收不收回看鼠标横着到了哪，不看它离没离开侧栏这个框：侧栏左边留着 8 像素的缝、浮出时又从左边滑进来，
  // 鼠标停在最左边会被它滑过、判成「离开」，收回后又碰到感应带再浮出，来回抢（实测每 0.63 秒一次）。
  // 刚收回时感应带先不灵，鼠标离开最左边再回来才算，免得按 Esc 收回后它自己又冒出来
  document.addEventListener('pointermove', e => {
    if (e.clientX > 40) edgeOff = false;
    if (win.dataset.peek !== '1') return;
    if (e.clientX <= cssPx('--sidebar-w') + cssPx('--win-inset') + 16) { clearTimeout(hideT); hideT = 0; }
    else if (!hideT) hideT = setTimeout(() => { hideT = 0; if (!busy() && !sb.contains(document.activeElement)) SH.peekScope(false); }, 400);   // 在它的搜索框里打字时不收
  });
  document.addEventListener('pointerdown', e => { if (win.dataset.peek === '1' && !sb.contains(e.target) && !e.target.closest('.menu, .popover')) SH.peekScope(false); }, true);
  // 浮着的侧栏收回：浮着整块滑出窗口，滑完再悄悄归位（落回排版里时不带过渡，不然它先占住 288 宽再缩，把列表推开又滑回来）。
  // 按时间收尾、不等「动画放完」的通知：窗口在后台时那个通知会被压着不发，侧栏就一直卡在半收的状态、最左边也浮不出来了
  let outT = 0;
  const settlePeek = () => { if (win.dataset.peek !== 'out') return; sb.style.transition = 'none'; delete win.dataset.peek; sb.offsetWidth; sb.style.transition = ''; };
  win.append(sb, sbEdge, stage, traffic());
  // 窗口在不在前台：不在前台时三层玻璃都变平、不透（令牌「窗口在后台」那一组）。对照面板可以临时钉成前台或后台看效果
  function setActive() {
    const forced = window.COMPARE && COMPARE.windowMode();
    const on = forced ? forced === '前台' : document.hasFocus();
    if (on) delete win.dataset.inactive; else win.dataset.inactive = '';
  }
  addEventListener('focus', setActive); addEventListener('blur', setActive);

  // 滚动边缘效果：内容滚到工具栏下面时，顶部才出现一层渐隐的模糊
  [listScroll, detailScroll].forEach(sc => sc.addEventListener('scroll', () => { sc.parentElement.querySelector(':scope > .edge').style.opacity = Math.min(1, sc.scrollTop / 14); }, { passive: true }));
  // 有常显滚动条时（接了鼠标），内容的中线会往左偏半个滚动条宽；量出来交给工具栏一起算，标题和按钮才不会错开
  const gutter = new ResizeObserver(es => es.forEach(e => e.target.parentElement.style.setProperty('--sbw', (e.target.offsetWidth - e.target.clientWidth) + 'px')));
  [listScroll, detailScroll].forEach(sc => gutter.observe(sc));
  listPane.addEventListener('mousedown', () => { win.dataset.focus = 'list'; }, true);
  detailPane.addEventListener('mousedown', () => { win.dataset.focus = 'detail'; }, true);

  // 分段选择：选中块是一块会滑动的玻璃
  function segmented(opts, cur, onPick) {
    const lens2 = h('i', { class: 'seg-lens' });
    const btns = opts.map(([v, label]) => h('button', { class: v === cur ? 'on' : '', dataset: { v }, onclick: () => { set(v, true); onPick(v); } }, label));
    const el = h('div', { class: 'cap seg' }, lens2, btns);
    function set(v, anim) {
      const b = btns.find(x => x.dataset.v === v); if (!b) return;
      btns.forEach(x => x.classList.toggle('on', x === b));
      if (!anim) lens2.style.transition = 'none';
      lens2.style.width = b.offsetWidth + 'px'; lens2.style.transform = `translateX(${b.offsetLeft - 3}px)`;
      if (!anim) requestAnimationFrame(() => { lens2.style.transition = ''; });
    }
    requestAnimationFrame(() => set(cur, false));
    el.set = set;
    return el;
  }

  // —— 侧栏底部：正在进行的任务，和设置、设计规范、快捷键
  function renderFoot() {
    const running = S.C.items.filter(i => i.proc === 'running').length, failed = S.C.items.filter(i => i.proc === 'failed').length;
    put(sbFoot,
      running || failed ? h('button', { class: 'sb-task', title: '是哪几条', onclick: e => ACT.tasksMenu(e.currentTarget) },
        running ? h('span', { class: 'sb-task-row' }, h('span', { class: 'proc-dot running' }), `AI 正在整理 ${running} 条`) : null,
        failed ? h('span', { class: 'sb-task-row' }, h('span', { class: 'proc-dot failed' }), `${failed} 条抓取失败`) : null) : null,
      h('div', { class: 'sb-foot-row' },
        h('button', { class: 'btn-row' + (st.ws === '设置' ? ' on' : ''), title: '设置 ⌘,', onclick: () => go('设置', [], { nav: 'root' }) }, icon('gear', 'lg')),
        h('button', { class: 'btn-row' + (st.ws === '设计' ? ' on' : ''), title: '设计规范（原型用，旧版的，换装完再定去留）', onclick: () => go('设计', [], { nav: 'root' }) }, icon('swatch', 'lg')),
        h('button', { class: 'btn-row', title: '键盘快捷键 ?', onclick: () => SH.shortcuts && SH.shortcuts() }, icon('keyboard', 'lg')),
        window.COMPARE ? COMPARE.button() : null));
  }
  const renderSidebar = () => { updateNav(); renderFoot(); };

  // —— 布局：几栏怎么分宽度（规则写在根目录 DESIGN.md 的「布局」）
  //    列表栏是阅读的最佳宽度（648），窗口变窄时它不动：先缩详情（到 500），再收起侧栏；两栏都放不下时一次只显示一栏——
  //    详情铺满整个窗口、从右边推进来盖住列表，关掉回到列表（不把列表压窄，也不让详情只盖住一半、把列表的字拦腰挡住）；
  //    窗口变宽时反过来。列表有一个「想要的宽度」（默认 648，拖分隔线可以改），详情吃掉剩下的全部；拖得比 648 宽的那截，窗口变窄时先让掉
  function computeLayout() {
    // 内容板里能放白块的宽度：窗口减去两边留的玻璃（底板 8、内容板 8）；侧栏开着再减去侧栏和它后面的缝
    const W = innerWidth - 2 * cssPx('--win-inset') - 2 * cssPx('--block-inset'), sbCol = cssPx('--sidebar-w') + cssPx('--panel-gap'), gap = blockGap();
    const prefOpen = st.scopePref === 'open';
    if (st.mode === 'none') return { scope: prefOpen ? 'open' : 'closed', list: null, detail: 0, mode: 'none' };
    if (st.full) return { scope: 'closed', list: 0, detail: W, mode: 'full' };
    const pref = st.listUser || cssPx('--list-split-w'), dMin = cssPx('--detail-min-w'), keep = Math.min(pref, cssPx('--list-split-w'));
    const fit = stageW => { const list = Math.max(keep, Math.min(pref, stageW - gap - dMin)); return stageW - gap - list >= dMin ? { list, detail: stageW - gap - list } : null; };
    let open = prefOpen, f = open ? fit(W - sbCol) : null;
    if (open && !f) open = false;
    if (!open) f = fit(W);
    if (!f) return { scope: 'closed', list: null, detail: W, mode: 'overlay' };
    return { scope: open ? 'open' : 'closed', list: f.list, detail: f.detail, mode: 'split' };
  }
  // 列表和详情之间留一条玻璃缝
  const blockGap = () => cssPx('--block-inset');
  // anim：true 放动画（点出来的变化）；false 直接到位；'resize' 拖窗口——宽度跟手直接到位，只有跨过分界的那一下放动画：
  // 侧栏整块滑进滑出（CSS 过渡，它的宽度不随窗口变，所以不会追窗口）；两栏 ⇄ 一栏时详情的左边缘滑过去盖住列表或退回去（slideCover）
  let shown = null;
  function applyLayout({ anim = true, anchor = null } = {}) {
    const L = computeLayout(), was = shown, resize = anim === 'resize';
    shown = L.mode;
    if (!resize) endCover();
    if (!anim) win.classList.add('no-anim');
    if (resize) { win.classList.add('win-resize'); clearTimeout(applyLayout.rt); applyLayout.rt = setTimeout(() => win.classList.remove('win-resize'), 200); }
    win.dataset.scope = L.scope;
    if (L.scope === 'open') delete win.dataset.peek;   // 窗口拉宽到放得下了：浮着的侧栏直接归位
    const listW = L.mode === 'split' ? L.list + 'px' : L.mode === 'full' ? '0px' : '100%';
    if (resize && was === 'split' && L.mode === 'overlay') slideCover(cssPx('--block-inset'), () => setListW('100%', true));   // 列表等被盖住了才铺满
    else if (resize && was === 'overlay' && L.mode === 'split') { setListW(listW, true); slideCover(cssPx('--block-inset') + L.list + blockGap(), null); }   // 盖着的时候先换好宽度，再露出来
    else if (!(win.dataset.cover && L.mode === 'overlay')) setListW(listW);
    win.dataset.detail = L.mode;
    if (L.detail) win.style.setProperty('--detail-target', L.detail + 'px');
    if (!anim) { cancelAnimationFrame(applyLayout.r); applyLayout.r = requestAnimationFrame(() => { applyLayout.r = requestAnimationFrame(() => win.classList.remove('no-anim')); }); }
    else if (!resize && (L.mode === 'split' || L.mode === 'none')) { detailPane.classList.add('moving'); clearTimeout(applyLayout.t); applyLayout.t = setTimeout(() => detailPane.classList.remove('moving'), MO.t('layout') + 80); }
    if (anim && !resize && (was === 'none') !== (L.mode === 'none')) { detailPane.classList.add('sliding'); clearTimeout(applyLayout.s); applyLayout.s = setTimeout(() => detailPane.classList.remove('sliding'), MO.t('layout') + 80); }
    if (anchor) keepAnchor(anchor);
    if ((was === 'full' || was === 'overlay') && L.mode !== was) revealSoon();   // 列表从藏着、被盖着到露出来（退出铺满、窄窗口关上详情）：在详情里一路翻到的那条要露在列表里
    return L;
  }
  const revealSoon = () => { const id = S.sel.cursor || st.d, ws = WS[st.ws], show = () => { const r = id && SH.rowEl(id); if (ws.reveal) ws.reveal(id); else if (r) r.scrollIntoView({ block: 'nearest' }); }; if (id) { requestAnimationFrame(show); setTimeout(show, MO.t('layout') + 60); } };
  const setListW = (v, instant) => {
    if (instant) listPane.style.transition = 'none';
    win.style.setProperty('--list-cur', v);
    if (instant) { listPane.offsetWidth; listPane.style.transition = ''; }
  };
  // 两栏 ⇄ 一栏：详情先原地变成「盖在上面」的样子（左边缘还在列表右边），再把左边缘滑到 to；拖到一半又拖回去，就从当时的位置往回滑
  let coverT = 0, coverDone = null;
  function slideCover(to, done) {
    clearTimeout(coverT);
    if (!win.dataset.cover) { detailPane.style.setProperty('--cover', detailPane.offsetLeft + 'px'); detailPane.offsetWidth; win.dataset.cover = '1'; detailPane.offsetWidth; }
    detailPane.style.setProperty('--cover', to + 'px');
    coverDone = done;
    coverT = setTimeout(endCover, MO.t('layout') + 40);
  }
  function endCover() {
    clearTimeout(coverT);
    if (!win.dataset.cover) return;
    delete win.dataset.cover;
    const d = coverDone; coverDone = null; if (d) d();
  }
  // 列表区「变完之后」有多宽（卡片瀑布流要先按这个宽度排好，再和面板一起滑过去）
  function listWidthTarget() {
    const L = computeLayout(), sbCol = cssPx('--sidebar-w') + cssPx('--panel-gap');
    const stageW = innerWidth - 2 * cssPx('--win-inset') - 2 * cssPx('--block-inset') - (L.scope === 'open' ? sbCol : 0);
    return L.mode === 'split' ? L.list : L.mode === 'full' ? null : stageW;
  }
  // 列表变窄、文字重新折行时，把点中的那一行钉在原来的高度，不让它跳走
  function keepAnchor(id) {
    const row = SH.rowEl(id);
    if (!row) return;
    const top0 = row.getBoundingClientRect().top;
    // 每一帧重新找这一行（中途可能被重画成新的元素），找不到就不动
    MO.during(cssPx('--t-layout') + 40, () => { const r = SH.rowEl(id); if (!r) return; const dt = r.getBoundingClientRect().top - top0; if (Math.abs(dt) > .5) listScroll.scrollTop += dt; });
  }

  // 分隔线：拖动改的是列表想要的宽度（详情吃掉剩下的），双击恢复 648
  divider.addEventListener('pointerdown', e => {
    if (st.mode !== 'split') return;
    e.preventDefault(); divider.setPointerCapture(e.pointerId); win.classList.add('no-anim', 'resizing');
    const x0 = e.clientX, l0 = listPane.offsetWidth;
    const move = ev => { st.listUser = Math.max(cssPx('--list-min-w'), l0 + (ev.clientX - x0)); applyLayout({ anim: false }); win.classList.add('no-anim'); };
    const up = () => { divider.removeEventListener('pointermove', move); win.classList.remove('no-anim', 'resizing'); };
    divider.addEventListener('pointermove', move); divider.addEventListener('pointerup', up, { once: true });
  });
  divider.addEventListener('dblclick', () => { st.listUser = null; applyLayout(); });
  // 拖窗口边缘时每一帧直接排好，只有跨过分界（收起侧栏、只显示一栏）的那一下放动画。
  // 放的动画都和窗口宽度无关（侧栏滑出的距离、详情左边缘滑到哪），窗口接着拖也不会一边动画一边追窗口
  // （原来是各栏宽度带过渡，拖一帧重新起一次，实测慢慢往里挪、到分界「啪」地跳回去）
  let rz = 0;
  addEventListener('resize', () => {
    if (rz) return;
    rz = requestAnimationFrame(() => { rz = 0; applyLayout({ anim: 'resize' }); });
  });

  // —— 详情：打开、换一条（按上下方向换）、关闭
  function detailToolbar(id) {
    const ws = WS[st.ws];
    const t = ws.detailTitle ? ws.detailTitle(id) : '';
    const it = S.item(id);
    const actions = ws.detailActions ? ws.detailActions(id) : it ? ACT.buttons(id, { size: 'lg', cap: true }) : [];
    const more = it ? capBtn('more', '更多', b => ACT.moreMenu(b, [id])) : ws.detailMore ? capBtn('more', '更多', b => ws.detailMore(b, id)) : null;
    // 按管什么分两组，各装一个胶囊：左边管这个面板（关闭、铺满），右边是对这一条的操作（连「更多」）。原来右边三块挨着、看着零碎
    detailTb.set({
      l: [cap(capBtn('close', st.full ? '关闭' : '关闭 Esc', () => SH.close()), capBtn(st.full ? 'shrink' : 'expand', st.full ? '恢复分栏 Esc' : '铺满窗口阅读 ⇧⌘↩', () => SH.toggleFull(), { cls: 'cap-full' }))],
      t, n: '',
      r: actions.length || more ? h('div', { class: 'cap' }, actions, more) : null,
    });
  }
  function renderDetail(id, dir) {
    const ws = WS[st.ws];
    const content = h('div', { class: 'detail-content' + (ws.paper ? ' paper-able' : '') });
    const multi = S.sel.ids.size > 1 && S.sel.ids.has(id);
    detailPane.dataset.kind = ws.detailKind || 'read';   // 读的一组还是看的一组：详情多宽只看这个（样式-外壳.css 的 .detail-pane[data-kind]）
    if (multi) ACT.stackView(content, S.selected());
    else ws.detail(content, id, api);
    if (multi) detailTb.set({ l: [cap(capBtn('close', '关闭 Esc', () => SH.close()))], t: `已选 ${S.sel.ids.size} 条`, n: '', r: null });
    else detailToolbar(id);
    if (detailBox.children.length && dir !== null) { MO.swap(detailBox, content, dir); detailScroll.scrollTop = 0; }
    else { put(detailBox, content); detailScroll.scrollTop = 0; }
    watchHead(detailTb, detailScroll, content);
  }
  // 页面里有作者那一行（data-author-head）时，工具栏先不写作者，免得一上来写两遍；那一行看不见了再淡入：滚到工具栏下面，
  // 或者钻进页面里停在顶上的那一块（data-pinned：视频详情往下滚时停住的播放区）底下。详情和作者页共用
  function watchHead(tb, scroller, content) {
    if (tb.off) tb.off(); tb.off = null;
    const head = content.querySelector('[data-author-head]'), pin = content.querySelector('[data-pinned]');
    tb.el.classList.toggle('title-later', !!head);
    tb.el.classList.remove('title-on');
    if (!head) return;
    const on = v => tb.el.classList.toggle('title-on', v);
    if (pin) {   // 停住的那一块紧贴在工具栏下面、跟着滚动变大变小：作者那一行的下沿高过它的下沿就是看不见了，滚一下量一次（一下跳很远也量得对）
      const look = () => on(head.getBoundingClientRect().bottom <= pin.getBoundingClientRect().bottom);
      scroller.addEventListener('scroll', look, { passive: true }); tb.off = () => scroller.removeEventListener('scroll', look);
      return;
    }
    const io = new IntersectionObserver(([e]) => on(!e.isIntersecting && e.boundingClientRect.top < e.rootBounds.top),
      { root: scroller, rootMargin: `-${cssPx('--toolbar-h')}px 0px 0px 0px` });
    io.observe(head); tb.off = () => io.disconnect();
  }
  let readTimer = null;
  const canOpen = (ws, id) => !!(ws && ws.detail && (S.item(id) || ws.hasDetail && ws.hasDetail(id)));
  // 打开就算读过（进列表时自动打开的也算——看见了就是读过）；停不到 0.7 秒就换走的不算，用方向键一路按下去不会全被标掉
  function openDetail(id, dir = 0) {
    if (!canOpen(WS[st.ws], id)) return;
    if (st.mode === 'none') { st.mode = 'split'; renderDetail(id, null); const L = applyLayout({ anchor: id }); entrance(L.mode); }
    else renderDetail(id, dir);
    markOpen(id);
    clearTimeout(readTimer);
    const it = S.item(id);
    if (it && !it.read) readTimer = setTimeout(() => S.setRead([id], true, true), 700);
  }
  // 详情进场：面板用弹簧曲线从右边推进来，内容稍晚一点淡入；盖上来的模式整块从右边滑入
  function entrance(mode) {
    if (mode === 'overlay') MO.animate(detailPane, [{ transform: 'translateX(100%)' }, { transform: 'none' }], { d: 'layout', ease: 'layout' });
    else MO.animate(detailInner, [{ opacity: 0, transform: 'translateX(24px)' }, { opacity: 1, transform: 'none' }], { d: 'layout', ease: 'layout', delay: 40, fill: 'backwards' });
  }
  function closeDetail() {
    if (st.mode === 'none') return;
    const anchor = st.d;
    const finish = () => { st.mode = 'none'; st.full = false; applyLayout({ anchor }); markOpen(null); setTimeout(() => { if (st.mode === 'none') put(detailBox); }, cssPx('--t-layout') + 80); };
    if (win.dataset.detail === 'overlay') {
      win.classList.add('uncovering');
      MO.animate(detailPane, [{ transform: 'none' }, { transform: 'translateX(100%)' }], { d: 'control', ease: 'out', fill: 'forwards' }).finished.then(() => { detailPane.getAnimations().forEach(a => a.cancel()); win.classList.remove('uncovering'); finish(); });
    }
    else { MO.animate(detailInner, [{ opacity: 1 }, { opacity: 0, transform: 'translateX(16px)' }], { d: 'layout', ease: 'layout' }); finish(); }
  }
  const markOpen = id => { listScroll.querySelectorAll('[data-id].open').forEach(el => el.classList.remove('open')); if (id) { const el = listScroll.querySelector(`[data-id="${CSS.escape(id)}"]`); if (el) el.classList.add('open'); } };

  // —— 地址变化时：换工作区、换范围、开关详情
  const api = {
    toolbar: o => { st.tbNormal = { ...st.tbNormal, ...o }; if (S.sel.ids.size < 2) listTb.set(o); }, setOrder: ids => { st.order = ids; }, scroller: listScroll, detailScroller: detailScroll,
    segmented, cap, capBtn, open: (id, o) => SH.open(id, o), close: () => SH.close(),
    // 告诉外壳这一页的内容栏多宽、左右留多少，工具栏的标题和右边的控件就对齐到同样的两条线；
    // lane：右边给时间轴留多宽的道。整页固定留，不看这次有没有时间轴，切换分页时内容才不左右跳
    column: ({ w = '100%', pad = 28, lane = 0 } = {}) => {
      listPane.style.setProperty('--col-w', typeof w === 'number' ? w + 'px' : w); listPane.style.setProperty('--col-pad', pad + 'px');
      if (lane) listPane.style.setProperty('--lane', lane + 'px'); else listPane.style.removeProperty('--lane');
    },
  };
  // 搜全部内容的结果页（keepScope）不换中间这一栏：留着刚才那个来源的分类和作者，只是不高亮哪一行
  function renderScope() {
    const keep = WS[st.ws] && WS[st.ws].keepScope, ws = keep ? WS[st.scopeWs] : WS[st.ws];
    if (!keep) st.scopeWs = st.ws;
    if (ws && ws.scope) ws.scope(scopeInner, keep ? ['搜索'] : HM.route().path, api); else put(scopeInner);
  }
  const scopeOn = () => { const r = scopeInner.querySelector('.scope-row.on'); if (r) r.scrollIntoView({ block: 'nearest' }); };   // 换了页：下面那一栏里选着的那一行露出来（比如设置的「资料库」原来半截压在底下）
  // —— 记住每个列表看到哪一条：记「最上面露出来的那一条、离列表顶多远」，不记滚了多少像素
  //    （没画过的行高度是估的，回来重画以后同样的像素数会对不上原来那条，实测翻到第 301 条回来落在第 285 条）
  function viewMark() {
    const sr = listScroll.getBoundingClientRect(), edge = sr.top + cssPx('--toolbar-h');
    const el = [...listScroll.querySelectorAll('[data-id]')].find(e => e.getBoundingClientRect().bottom > edge + 4);
    return { y: listScroll.scrollTop, id: el ? el.dataset.id : null, dy: el ? el.getBoundingClientRect().top - sr.top : 0, d: st.mode !== 'none' ? st.d : null };
  }
  function toMark(m) {
    if (!m || m.y <= 0) { listScroll.scrollTop = 0; return; }
    const ws = WS[st.ws];
    if (m.id && ws.scrollToId && ws.scrollToId(m.id, m.dy)) return;
    listScroll.scrollTop = m.y;
    const el = m.id && listScroll.querySelector(`[data-id="${CSS.escape(m.id)}"]`);
    if (el) listScroll.scrollTop += el.getBoundingClientRect().top - listScroll.getBoundingClientRect().top - m.dy;
  }
  // —— 前进后退：和浏览器一样，换一个页面就记一步（从侧栏切过去也算），同一个列表里换着看哪一条不算；⌘[ ⌘] 和两指横划都走这里。
  //    工具栏最左边的「‹」只在从内容里点进去的页面出（作者、#分类、搜索到的作者、已入库的知识库条目……）；侧栏是最上一层，切过去不出。
  //    回到一页时靠上面记的那一条回到原位，当时开着的详情也一起回来
  const past = [], ahead = [];
  const here = () => ({ hash: st.hash, key: st.key, label: listTb.title.textContent.trim() || st.ws, deep: st.deep });
  function step(dir) {
    const list = dir === 'back' ? past : ahead, e = list[list.length - 1];
    if (!e) return false;
    if (e.hash === location.hash) { list.pop(); return step(dir); }
    HM.nav = dir; location.hash = e.hash; return true;
  }
  const back = () => step('back'), forward = () => step('forward');
  const backBtn = () => { const e = past[past.length - 1]; return e && st.deep ? cap(capBtn('back', `返回 ${e.label} ⌘[`, back)) : null; };

  function renderList(fade) {
    const ws = WS[st.ws], r = HM.route();
    st.order = []; st.tbNormal = {};
    listPane.querySelectorAll(':scope > .pane-float').forEach(x => x.remove());
    listPane.style.removeProperty('--lane'); listScroll.classList.remove('has-rail');
    listScroll.classList.toggle('on-glass', ws.listSurface === 'glass');
    listTb.set({ l: [sbBack, backBtn()], t: '', n: '', tip: '', r: null });
    api.column();
    ws.list(listScroll, r.path, api);
    watchHead(listTb, listScroll, listScroll);
    toMark(st.scroll.get(st.key));
    listPane.querySelector(':scope > .edge').style.opacity = Math.min(1, listScroll.scrollTop / 14);
    if (fade) MO.animate(listScroll, [{ opacity: 0, transform: 'translateY(6px)' }, { opacity: 1, transform: 'none' }], { d: 'swap', ease: 'out' });
    if (st.d) markOpen(st.d);
  }
  // 进列表时自动打开第一条：所有带详情的列表都开（图片墙也开——光有一面墙占满窗口反而空），开着详情时图片墙缩成两列；
  // 搜索结果也开（回车才出结果，不会边打字边换）；作者目录不是内容列表
  const autoFirst = (ws, path) => !!ws.autoOpen && !(path[0] === '作者' && !path[1]);
  // 窗口窄到一次只显示一栏时不自动开，不然一进来只看得到详情、看不到列表
  const splitFits = () => { const m0 = st.mode; st.mode = 'split'; const ok = computeLayout().mode === 'split'; st.mode = m0; return ok; };
  const FIRST = {};   // 「第一条」：列表画好才知道是谁
  function onRoute() {
    const r = route();
    const wsName = WS[r.ws] ? r.ws : HOME, ws = WS[wsName];
    const key = wsName + '/' + r.path.join('/') + HM.href('', [], null, r.params).replace(/^#\/?/, '');   // 搜索条件不同算不同的页
    if (st.key) st.scroll.set(st.key, viewMark());
    HM.closeFloat();
    const wsChanged = wsName !== st.ws, keyChanged = key !== st.key, arrive = wsChanged || keyChanged;
    const nav = HM.nav; HM.nav = HM.navReplace = null;
    if (win.dataset.peek && !busy() && !sb.contains(document.activeElement)) SH.peekScope(false);   // 在浮出来的侧栏里选了一项（在它里面打字不算，比如给分类改名）
    if (arrive && st.key) {
      const was = here();
      if (nav === 'back' || nav === 'forward') { const e = (nav === 'back' ? past : ahead).pop(); (nav === 'back' ? ahead : past).push(was); st.deep = e.deep; }
      else { past.push(was); if (past.length > 200) past.shift(); ahead.length = 0; st.deep = nav !== 'root'; }
    }
    if (wsChanged && st.mode !== 'none') { st.mode = 'none'; st.full = false; put(detailBox); }
    // 到一个列表、地址里没说开哪条：去过的回到上次离开时的样子（开着哪条还开哪条，关着就关着），第一次来打开第一条
    const m = arrive && !r.d ? st.scroll.get(key) : null;
    let d = arrive && !r.d ? (m ? m.d : autoFirst(ws, r.path) && (st.mode !== 'none' || splitFits()) ? FIRST : null) : r.d;
    if (d && d !== FIRST && !canOpen(ws, d)) d = null;
    // 到一个页面时详情要开着：直接摆好、不从右边滑进来，列表按最终的宽度画、摆回原位
    // （边滑边摆时，列表变窄、文字重新折行，几处保持位置的办法互相纠正，实测每来回一次偏几到几十像素）
    const placed = arrive && !!d && st.mode === 'none';
    if (placed) st.mode = 'split';
    const first = !st.ws;
    st.ws = wsName; st.key = key;
    win.dataset.ws = wsName;
    detailPane.classList.toggle('has-paper', !!WS[wsName].paper);
    const scopeSame = ws.keepScope || st.scopeWs === wsName;
    if (wsChanged) { renderSidebar(); renderScope(); applyLayout({ anim: !first && !placed }); if (!first && !scopeSame) MO.animate(scopeInner, [{ opacity: 0, transform: 'translateY(4px)' }, { opacity: 1, transform: 'none' }], { d: 'swap', ease: 'out' }); }
    else if (keyChanged) { const w = WS[wsName]; if (w.scopeUpdate) w.scopeUpdate(r.path); else renderScope(); }
    if (placed && !wsChanged) applyLayout({ anim: false });
    if (arrive) { st.routing = true; S.clearSel(); st.routing = false; renderList(!first); scopeOn(); }   // 换页时清掉选中：详情由下面按新地址摆，不让「退出多选」拿旧的那条在新页面里画
    if (d === FIRST) {
      d = st.order.find(id => canOpen(ws, id)) || null;
      if (!d && placed) { st.mode = 'none'; applyLayout({ anim: false }); }   // 空列表：不开
    }
    if (d !== r.d) history.replaceState(null, '', HM.href(wsName, r.path, d, r.params));
    if (d !== st.d || (d && (placed || st.mode === 'none'))) {
      const prev = st.d; st.d = d;
      if (d) {
        const a = st.order.indexOf(prev), b = st.order.indexOf(d);
        if (!S.sel.ids.has(d)) S.select(d, 'single', st.order);
        openDetail(d, placed ? null : a < 0 || b < 0 ? 0 : b > a ? 1 : -1); revealSoon();   // 从 ⌘K、搜索、「去看看」跳来的那条也露在列表里（本来就看得见的不动）
        if (placed) MO.animate(detailInner, [{ opacity: 0 }, { opacity: 1 }], { d: 'swap', ease: 'out' });
      } else closeDetail();
    }
    st.hash = location.hash;
  }

  // —— 对外
  const SH = window.SH = {
    win, stage, listScroll, detailScroll, api, st, segmented, cap, capBtn, listWidthTarget, sbSearch,
    get order() { return st.order; },
    open(id, { replace } = {}) { const r = route(); go(r.ws, r.path, { d: id, replace: replace != null ? replace : st.mode !== 'none', params: r.params }); },
    close() { const r = route(); if (st.d) go(r.ws, r.path, { d: null, replace: true, params: r.params }); },
    refreshList() { st.scroll.set(st.key, viewMark()); renderList(false); },
    // 换筛选（全部/未读/星标/已入库）等于换了一个列表：从头看；详情开着的话换成新列表的第一条（自动打开的列表才这样），你关掉了就保持关着
    refilter() {
      st.scroll.delete(st.key); renderList(true);
      const ws = WS[st.ws], r = route();
      if (st.mode === 'none' || !autoFirst(ws, r.path)) return;
      const d = st.order.find(id => canOpen(ws, id));
      if (!d) SH.close(); else if (d !== st.d) go(r.ws, r.path, { d, replace: true, params: r.params });
    },
    back, forward, canGo: dir => (dir === 'back' ? past : ahead).length > 0,
    setActive, relayout: () => applyLayout({ anim: false }),
    refreshScope: renderScope, refreshSidebar: renderSidebar, navOrder: () => navRows.filter(r => !r.hidden).map(r => r.dataset.ws), goSource,   // ⌘1–9 按侧栏从上到下的顺序（没列出来的不算）
    refreshDetail() { if (!st.d || st.mode === 'none') return; const y = detailScroll.scrollTop; renderDetail(st.d, null); detailScroll.scrollTop = y; },
    refreshDetailToolbar() { if (st.d && st.mode !== 'none' && S.sel.ids.size < 2) detailToolbar(st.d); },
    toggleScope() {
      if (win.dataset.peek === '1') { SH.peekScope(false); return; }
      const want = win.dataset.scope === 'open' ? 'closed' : 'open';
      st.scopePref = want;
      const L = applyLayout({ anchor: st.d });
      if (want === 'open' && L.scope === 'closed') SH.peekScope(true);   // 放不下：浮在列表上面，用完收回
    },
    peekScope(on) {
      clearTimeout(peekT); clearTimeout(hideT); hideT = 0;
      if (on) { if (win.dataset.scope === 'closed') win.dataset.peek = '1'; }
      else if (win.dataset.peek === '1') { win.dataset.peek = 'out'; edgeOff = true; clearTimeout(outT); outT = setTimeout(settlePeek, MO.t('layout') + 40); }
    },
    toggleFull() { if (st.mode === 'none' || win.dataset.detail === 'overlay') return; st.full = !st.full; applyLayout(); if (st.d) detailToolbar(st.d); },
    isOpen: () => st.mode !== 'none', current: () => st.d,
    rowEl: id => listScroll.querySelector(`[data-id="${CSS.escape(id)}"]`),
  };

  // 列表原来是空的（全删了、全挪走了）：有东西回来（撤销、新收藏）就整页重画，不交给各来源只改已有的卡片
  const passItems = (ws, ids) => { if (!ws || !ws.onItems) return; if (listScroll.querySelector('[data-id]')) ws.onItems(ids); else SH.refreshList(); };
  S.on('items', ids => { renderSidebar(); const ws = WS[st.ws]; passItems(ws, ids); if (st.d && ids && ids.includes(st.d)) { if (ws.detailUpdate) { ws.detailUpdate(st.d); SH.refreshDetailToolbar(); } else SH.refreshDetail(); } });
  // 新收藏进来直接放进当前列表：都是你自己存的，不用「N 条新收藏」那种提醒
  S.on('arrive', ids => { renderSidebar(); passItems(WS[st.ws], ids); });
  S.on('cats', () => renderScope());
  S.on('authors', () => renderScope());
  S.on('sel', () => {
    listScroll.querySelectorAll('[data-id].sel').forEach(el => { if (!S.sel.ids.has(el.dataset.id)) el.classList.remove('sel'); });
    S.sel.ids.forEach(id => { const el = SH.rowEl(id); if (el) el.classList.add('sel'); });
    const ws = WS[st.ws]; if (ws && ws.onSel) ws.onSel();
    // 选中两条以上：工具栏变成批量操作；详情里显示叠起来的几张卡片
    const multi = S.sel.ids.size > 1;
    listTb.el.classList.toggle('sel-mode', multi);
    if (multi) listTb.set(ACT.selectionToolbar(S.selected()));
    else if (st.wasMulti) listTb.set({ t: st.tbNormal.t || '', n: st.tbNormal.n ?? '', tip: st.tbNormal.tip || '', r: st.tbNormal.r || null });
    if (!st.routing && st.d && st.mode !== 'none' && (multi || st.wasMulti)) { const one = !multi && S.sel.ids.size === 1 && S.selected()[0]; if (one && one !== st.d) SH.open(one, { replace: true }); else renderDetail(st.d, null); }   // 退回一条：真的打开它（地址、列表上的「开着」跟着换），不只是详情换内容
    st.wasMulti = multi;
  });

  document.addEventListener('DOMContentLoaded', () => {
    document.getElementById('app').append(win);
    window.addEventListener('hashchange', onRoute);
    setActive();
    onRoute();
  });
})();
