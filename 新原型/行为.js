/* PROTOTYPE — 操作：标星、分类、进知识库、复制给 AI、废纸篓（单条和多条同一套）；右键菜单；键盘；触控板两指横划返回前进；框选。
   常用操作都是一步：行内按钮、键盘、右键、拖放，哪种顺手用哪种 */
(function () {
  const { h, put, menu, popover, toast } = window.HM;

  // 操作对象：选中了几条就对几条，没选中就对光标所在的那条
  const real = ids => ids.filter(id => S.item(id));
  const targets = id => real((id && !S.sel.ids.has(id)) ? [id] : (S.sel.ids.size ? S.selected() : (S.sel.cursor ? [S.sel.cursor] : (SH.current() ? [SH.current()] : []))));
  const rowOf = id => SH.rowEl(id);
  const pulse = el => el && MO.celebrate(el.querySelector('.ic') || el);

  function star(ids, btn) {
    if (!ids.length) return;
    const fromDetail = btn && btn.closest('.tb-detail');
    const v = S.toggleStar(ids);
    // 标星后行和工具栏会被重画成新元素，等画完再找到新的星星按钮弹一下
    if (v) requestAnimationFrame(() => {
      const row = rowOf(ids[0]);
      const b = fromDetail ? document.querySelector('.tb-detail [data-act="star"]') : (row && row.querySelector('[data-act="star"]')) || document.querySelector('.tb-detail [data-act="star"]');
      pulse(b && b.isConnected ? b : null);
    });
  }
  function copy(ids, btn) {
    if (!ids.length) return;
    S.copyPath(ids);
    if (btn) { const ic = btn.querySelector('.ic'); const old = ic.innerHTML; ic.replaceWith(icon('check', btn.dataset.size || 'lg')); btn.classList.add('done'); setTimeout(() => { btn.classList.remove('done'); const cur = btn.querySelector('.ic'); const n = icon('copy', btn.dataset.size || 'lg'); cur.replaceWith(n); }, 1300); }
    toast(ids.length > 1 ? `已复制 ${ids.length} 条的文件路径，粘贴给 AI 就能读` : '已复制文件路径，粘贴给 AI 就能读', { ic: 'copy' });
  }
  // 这几条从列表里拿走：行先淡出、高度收起，下面的行跟着合拢，收完再改数据
  function collapse(ids, done) {
    const rows = ids.map(rowOf).filter(Boolean);
    if (!rows.length || MO.reduced()) return done();
    rows.forEach(r => { r.style.overflow = 'hidden'; MO.animate(r, [{ opacity: 1, height: r.offsetHeight + 'px' }, { opacity: 0, height: '0px' }], { d: 'control', ease: 'out', fill: 'forwards' }); });
    setTimeout(done, MO.t('control'));
  }
  // 拿走的几条里有正开着的那条：详情换成它下面一条（下面没了换上面一条），和邮件一样，右边不一下子空掉；撤销时原来那条再打开
  function nextOpen(ids) {
    const cur = SH.current(), o = SH.order, i = o.indexOf(cur), rest = id => !ids.includes(id);
    if (i < 0 || rest(cur)) return {};
    return { next: o.slice(i + 1).find(rest) || o.slice(0, i).reverse().find(rest), reopen: () => { if (SH.order.includes(cur)) SH.open(cur, { replace: true }); } };
  }
  const leave = (ids, next) => { if (S.sel.ids.size) S.clearSel(); if (ids.includes(SH.current())) { if (next) SH.open(next, { replace: true }); else SH.close(); } };
  // 移到废纸篓：不弹确认，右下角的提示条上能撤销（⌘Z 也行）。从废纸篓放回也一样
  function trash(ids, restore = false) {
    if (!ids.length) return;
    const what = S.nameOf(ids), to = nextOpen(ids);
    collapse(ids, () => {
      S.setTrash(ids, !restore); const back = S.undoer(to.reopen); leave(ids, to.next);
      toast(restore ? `已把${what}从废纸篓放回` : `已把${what}移到废纸篓`, { ic: restore ? 'undo' : 'trash', action: { label: '撤销', onClick: back } });
    });
  }
  // 彻底删除：只在废纸篓里有。删了就找不回来，所以先弹确认框——全应用只有这一处要确认；进过知识库的，知识库条目留着
  async function purge(ids, all) {
    if (!ids.length) return;
    const n = ids.length;
    const ok = await HM.confirm({ title: all ? HM.pangu(`清空${SH.st.ws}的废纸篓？`) : n > 1 ? `彻底删除这 ${n} 条？` : '彻底删除这一条？', sub: (all ? `里面的 ${n} 条都会彻底删除，` : '') + '删了就找不回来，⌘Z 也撤销不了。进过知识库的，知识库里的条目还在。', ok: all ? '清空' : '彻底删除' });
    const to = nextOpen(ids);
    if (ok) collapse(ids, () => { leave(ids, to.next); S.purge(ids); });
  }
  const toggleRead = ids => { if (!ids.length) return; const v = !ids.every(id => S.item(id).read); S.setRead(ids, v); };
  // 进知识库：进过的不再进一遍——就一条的话直接去看它的知识库条目（和右键菜单一样），几条里有进过的只处理没进过的
  function ingest(ids) {
    const fresh = ids.filter(id => !S.item(id).kb);
    if (fresh.length) HM.ingest(fresh[0], fresh.length);
    else if (ids.length === 1) HM.go('知识库', [], { d: S.item(ids[0]).kb });
    else if (ids.length) toast(`这 ${ids.length} 条都已经在知识库里了`, { ic: 'book' });
  }
  // 打开原文：推文叫「原帖」，其他来源叫「原文」；自己拖进来的视频、文件是本机的文件，换成「在访达中显示」
  const local = it => !!it && !!(S.source(it.source) || {}).local;
  const origName = it => it && it.source === 'tweet' ? '原帖' : '原文';
  const origLabel = it => local(it) ? '在访达中显示' : `在浏览器打开${origName(it)}`;
  function openOriginal(ids) { if (!ids.length) return; const it = S.item(ids[0]); toast(local(it) ? `会在访达里选中「${it.title}」` : `会用浏览器打开${origName(it)}`, { ic: local(it) ? 'folder' : 'external' }); }

  // —— 放进分类：可以直接打字筛选或新建；勾选立刻生效
  function catPicker(anchor, ids) {
    const C = S.C;
    let q = '', cur = 0;
    const input = h('input', { placeholder: '搜索或新建分类', oninput: e => { q = e.target.value.trim(); cur = 0; draw(); }, onkeydown: e => {
      const rows = list.querySelectorAll('.pick-row');
      if (e.key === 'ArrowDown') { e.preventDefault(); cur = Math.min(rows.length - 1, cur + 1); draw(); }
      if (e.key === 'ArrowUp') { e.preventDefault(); cur = Math.max(0, cur - 1); draw(); }
      if (e.key === 'Enter') { e.preventDefault(); rows[cur] && rows[cur].click(); }
    } });
    const list = h('div', { class: 'pick-list' });
    const state = c => { const n = ids.filter(id => S.item(id).cats.includes(c.id)).length; return n === 0 ? 'off' : n === ids.length ? 'on' : 'mixed'; };
    function draw() {
      const shown = C.categories.filter(c => !q || c.name.toLowerCase().includes(q.toLowerCase()));
      const exact = C.categories.some(c => c.name === q);
      put(list, shown.map((c, i) => { const s = state(c); return h('button', { class: 'pick-row' + (i === cur ? ' hi' : ''), onmouseenter: () => { cur = i; list.querySelectorAll('.pick-row').forEach((r, k) => r.classList.toggle('hi', k === i)); },
          onclick: () => { const v = S.setCat(ids, c.id, s !== 'on'); if (v) pulse(anchor); draw(); } },
          h('span', { class: 'pick-check ' + s }, s === 'on' ? icon('check', 'md') : s === 'mixed' ? h('i') : null), icon('tag', 'md'), h('span', { class: 'grow' }, c.name), h('span', { class: 'pick-n' }, S.catCount('tweet', c.id) || ''));
        }),
        q && !exact ? h('button', { class: 'pick-row new' + (cur === shown.length ? ' hi' : ''), onclick: () => { const c = S.batch('新建分类并放进去', () => { const c = S.addCat(q); S.setCat(ids, c.id, true); return c; }); const back = S.undoer(); input.value = ''; q = ''; draw(); toast(`已新建分类「${c.name}」并放进去`, { ic: 'tag', action: { label: '撤销', onClick: back } }); } },
          h('span', { class: 'pick-check' }, icon('plus', 'md')), h('span', { class: 'grow' }, `新建分类「${q}」`)) : null);
    }
    draw();
    const p = popover(anchor, [h('div', { class: 'field pick-field' }, icon('search', 'md'), input), list, h('div', { class: 'pick-foot' }, ids.length > 1 ? `对选中的 ${ids.length} 条生效` : '勾选立即生效，可以放进多个分类')], { width: 260 });
    setTimeout(() => input.focus(), 30);
    return p;
  }

  // —— 更多菜单与右键菜单：同一套内容
  function itemsFor(ids) {
    const it = S.item(ids[0]), n = ids.length, many = n > 1;
    const allStar = ids.every(id => S.item(id).starred), allRead = ids.every(id => S.item(id).read);
    const one = !many && it;
    const inTrash = it && it.trashed;
    return [
      one ? { label: '打开', icon: 'eye', shortcut: '空格', onClick: () => SH.open(ids[0]) } : null,
      one ? { label: origLabel(it), icon: local(it) ? 'folder' : 'external', shortcut: 'O', onClick: () => openOriginal(ids) } : null,
      one && S.source(it.source).authorTitle ? { label: `打开${S.source(it.source).authorWord}页`, icon: 'person', onClick: () => HM.go(S.source(it.source).n, ['作者', it.author]) } : null,
      one ? { sep: true } : null,
      { label: allRead ? '标为未读' : '标为已读', icon: 'unread', shortcut: 'U', onClick: () => toggleRead(ids) },
      { label: allStar ? '取消标星' : '标星', icon: allStar ? 'starFill' : 'star', shortcut: 'S', onClick: () => star(ids) },
      { label: '放进分类…', icon: 'tag', shortcut: 'T', onClick: () => catPicker(rowOf(ids[0]) || document.querySelector('.tb-list .tb-right') || document.body, ids) },
      { label: it && it.kb && !many ? '查看知识库条目' : '进知识库…', icon: it && it.kb && !many ? 'bookFill' : 'book', shortcut: 'L', onClick: () => it && it.kb && !many ? HM.go('知识库', [], { d: it.kb }) : ingest(ids) },
      { label: many ? `复制 ${n} 条的路径给 AI` : '复制路径给 AI', icon: 'copy', shortcut: '⌘C', onClick: () => copy(ids) },
      { sep: true },
      inTrash ? { label: '从废纸篓放回', icon: 'undo', onClick: () => trash(ids, true) } : { label: many ? `把 ${n} 条移到废纸篓` : '移到废纸篓', icon: 'trash', shortcut: '⌘⌫', danger: true, onClick: () => trash(ids) },
      inTrash ? { label: many ? `彻底删除 ${n} 条…` : '彻底删除…', icon: 'trash', danger: true, onClick: () => purge(ids) } : null,
    ].filter(Boolean);
  }
  // 废纸篓列表最上面一行：淡淡的说明，右边一个「清空…」（先确认，和访达一样）
  const trashNote = () => h('div', { class: 'list-note trash-note' }, h('span', {}, '废纸篓不会自动清空，里面的内容随时可以放回。'), h('button', { class: 'btn sm', onclick: () => purge(SH.order.slice(), true) }, '清空…'));
  const moreMenu = (anchor, ids) => menu(anchor, itemsFor(ids), { width: 236, align: 'end' });
  // 右键没选中的那条：不改选中（和访达、邮件一样），菜单只管这一条；它外面画一圈强调色的框，菜单关掉框就没了
  function contextMenu(e, id) {
    e.preventDefault();
    const el = !S.sel.ids.has(id) && e.currentTarget;
    const m = menu({ x: e.clientX, y: e.clientY }, itemsFor(targets(id)), { width: 236, onClose: () => el && el.classList.remove('ctx') });
    if (m && el) el.classList.add('ctx');   // 开了菜单再画框：同一条连点两次右键时，先关掉的旧菜单不会把新画的框擦掉
  }

  // —— 行内和工具栏用的五个常用按钮
  function buttons(id, { size = 'md', cap = false } = {}) {
    const it = S.item(id);
    const b = (act, ic, title, fn, on) => h('button', { class: (cap ? 'cap-btn ' : 'act ') + act + (on ? ' on' : ''), title, dataset: { act, size }, onclick: e => { e.stopPropagation(); fn(e.currentTarget); } }, icon(ic, size));
    // 在废纸篓里只有「放回」和「彻底删除」（和照片的「最近删除」一样）：标星、分类这些对要扔掉的东西没意义，放回藏在「更多」里又难找
    if (it.trashed) return [b('restore', 'undo', '放回', () => trash([id], true)), b('purge', 'trash', '彻底删除… ⌘⌫', () => purge([id]))];
    return [
      b('star', it.starred ? 'starFill' : 'star', it.starred ? '取消标星 S' : '标星 S', btn => star([id], btn), it.starred),
      b('cat', 'tag', '放进分类 T', btn => catPicker(btn, [id]), it.cats.length > 0),
      b('kb', it.kb ? 'bookFill' : 'book', it.kb ? '已进知识库 · 查看条目' : '进知识库 L', () => it.kb ? HM.go('知识库', [], { d: it.kb }) : ingest([id]), !!it.kb),
      b('copy', 'copy', '复制路径给 AI ⌘C', btn => copy([id], btn)),
      b('orig', local(it) ? 'folder' : 'external', origLabel(it) + ' O', () => openOriginal([id])),
    ];
  }

  // —— 多选：工具栏变成批量操作；详情里显示叠起来的卡片
  function selectionToolbar(ids) {
    const n = ids.length, cb = SH.capBtn;
    const bin = ids.every(id => S.item(id).trashed);
    return { t: `已选 ${n} 条`, n: '', tip: '按住 ⌘ 继续点选 · Esc 取消',
      r: [h('div', { class: 'cap' }, bin ? [cb('undo', '放回', () => trash(S.selected(), true)), cb('trash', '彻底删除… ⌘⌫', () => purge(S.selected()))] : [cb('star', '标星 S', () => star(S.selected())), cb('tag', '放进分类 T', b => catPicker(b, S.selected())), cb('book', '进知识库 L', () => ingest(S.selected())), cb('copy', '复制路径给 AI ⌘C', b => copy(S.selected(), b)), cb('trash', '移到废纸篓 ⌘⌫', () => trash(S.selected()))]),
        h('div', { class: 'cap' }, h('button', { class: 'cap-btn txt', onclick: backToOne }, '取消'))] };
  }
  // 退出多选（Esc、「取消」）：回到正开着的那条（比如全选前在看的），它不在选中里就回到最后点的那条——列表、详情、地址始终说的是同一条
  const backToOne = () => { const c = SH.current(), ids = S.sel.ids; S.select(ids.has(c) ? c : ids.has(S.sel.cursor) ? S.sel.cursor : S.selected()[0], 'single', SH.order); };
  function stackView(box, ids) {
    const items = ids.map(S.item).filter(Boolean);
    const card = (it, i) => { const a = S.authorInfo(it); return h('div', { class: 'stack-card', style: { '--i': i } }, h('div', { class: 'stack-head' }, HM.avatar(a, 'xs'), h('b', {}, a.name), h('span', { class: 'muted' }, HM.ago(it.saved))), h('div', { class: 'stack-text' }, (it.title || it.text || '').slice(0, 90))); };
    put(box, h('div', { class: 'stack' },
      h('div', { class: 'stack-cards' }, items.slice(0, 3).reverse().map((it, i, arr) => card(it, arr.length - 1 - i))),
      h('div', { class: 'stack-t' }, `已选 ${items.length} 条`),
      h('div', { class: 'stack-s' }, '可以一起标星、放进分类、进知识库，或者一次复制路径给 AI'),
      h('div', { class: 'stack-actions' },
        h('button', { class: 'btn', onclick: () => star(ids) }, icon('star', 'md'), '标星'), h('button', { class: 'btn', onclick: e => catPicker(e.currentTarget, ids) }, icon('tag', 'md'), '放进分类'),
        h('button', { class: 'btn', onclick: () => ingest(ids) }, icon('book', 'md'), '进知识库'), h('button', { class: 'btn primary', onclick: e => copy(ids) }, icon('copy', 'md'), '复制路径给 AI'))));
  }

  // —— 键盘（正式版这些快捷键也挂在系统菜单里）
  const typing = e => e.target.closest && e.target.closest('input, textarea, [contenteditable]');
  // 卡片墙（小红书、视频这种几栏错开排的）上 ↑ ↓ 按眼睛看到的走：去正下方、正上方那张；J K 照旧按时间一条一条走
  function stacked(id, step) {
    const el = id && rowOf(id); if (!el || !el.matches('.xn, .vc')) return undefined;
    const a = el.getBoundingClientRect(), mid = a.left + a.width / 2;
    let best = null, gap = Infinity;
    SH.order.forEach(o => { const r = o !== id && rowOf(o); if (!r) return; const b = r.getBoundingClientRect(), d = step * (b.top - a.top); if (b.left <= mid && b.right >= mid && d > 1 && d < gap) { gap = d; best = o; } });
    return best;
  }
  function move(step, look) {
    const order = SH.order; if (!order.length) return;
    let i = order.indexOf(S.sel.cursor || SH.current());
    const near = look ? stacked(order[i], step) : undefined;
    if (near === null) return;   // 这一栏已经到头
    i = near ? order.indexOf(near) : i < 0 ? 0 : Math.max(0, Math.min(order.length - 1, i + step));
    const id = order[i];
    S.select(id, 'single', order);
    const ws = WS[SH.st.ws];
    if (ws && ws.reveal) ws.reveal(id); else { const el = rowOf(id); el && el.scrollIntoView({ block: 'nearest' }); }
    if (SH.isOpen()) SH.open(id, { replace: true });
  }
  document.addEventListener('keydown', e => {
    if (document.querySelector('.sheet-wrap, .palette-wrap, .menu, .popover') && e.key !== 'Escape') { if (!(e.metaKey && e.key === 'k')) return; }
    const k = e.key, cmd = e.metaKey || e.ctrlKey;
    if (cmd && k.toLowerCase() === 'k') { e.preventDefault(); window.PALETTE && PALETTE.open(); return; }
    if (cmd && k.toLowerCase() === 'f') { e.preventDefault(); if (e.shiftKey) HM.search.openAll(); else HM.search.openHere(); return; }   // ⌘F 搜这一页，⇧⌘F 搜全部
    if (typing(e)) { if (k === 'Escape') e.target.blur(); return; }
    const ids = targets();
    if (cmd && k.toLowerCase() === 'z') { e.preventDefault(); const u = S.undo(); if (u) undone(u); return; }
    if (cmd && k.toLowerCase() === 'a') { e.preventDefault(); if (SH.order.length) { S.sel.ids = new Set(SH.order); S.sel.base = new Set(SH.order); S.sel.cursor = SH.order[0]; S.emit('sel'); } return; }
    if (cmd && k.toLowerCase() === 'c') { if (getSelection().toString()) return; e.preventDefault(); copy(ids); return; }
    if (cmd && (k === 'Backspace' || k === 'Delete')) { e.preventDefault(); if (ids.length && ids.every(id => S.item(id).trashed)) purge(ids); else trash(ids); return; }   // 在废纸篓里按：和访达一样是彻底删除（先确认）
    if (cmd && e.altKey && k.toLowerCase() === 's') { e.preventDefault(); SH.toggleScope(); return; }
    if (cmd && e.shiftKey && k === 'Enter') { e.preventDefault(); SH.toggleFull(); return; }
    if (cmd && k === '[') { e.preventDefault(); SH.back(); return; }
    if (cmd && k === ']') { e.preventDefault(); SH.forward(); return; }
    if (cmd && k === ',') { e.preventDefault(); HM.go('设置', [], { nav: 'root' }); return; }
    if (cmd && /^[1-9]$/.test(k)) { e.preventDefault(); const ws = SH.navOrder()[+k - 1]; if (ws) SH.goSource(ws); return; }
    if (cmd || e.altKey) return;
    if (k === 'ArrowDown' || k === 'j') { e.preventDefault(); move(1, k === 'ArrowDown'); }
    else if (k === 'ArrowUp' || k === 'k') { e.preventDefault(); move(-1, k === 'ArrowUp'); }
    else if (k === ' ') { e.preventDefault(); const id = S.sel.cursor || SH.current(); if (SH.isOpen()) SH.close(); else if (id) SH.open(id); }
    else if (k === 'Enter') { const id = S.sel.cursor; if (id) SH.open(id); }
    else if (k === 'Escape') { if (SH.win.dataset.peek === '1') SH.peekScope(false); else if (S.sel.ids.size > 1) backToOne(); else if (SH.st.full && SH.isOpen()) SH.toggleFull(); else if (SH.isOpen()) SH.close(); else S.clearSel(); }   // 铺满时 Esc 先退回分栏（和系统里退出全屏一样），再按一次才关
    else if (k === 's') star(ids);
    else if (k === 't' && ids.length) { const r = rowOf(ids[0]); catPicker(r ? (r.querySelector('[data-act="cat"]') || r) : document.querySelector('.tb-detail .tb-right') || document.body, ids); }
    else if (k === 'l') ingest(ids);
    else if (k === 'u') toggleRead(ids);
    else if (k === 'o' && ids.length === 1) openOriginal(ids);
    else if (k === '?') SH.shortcuts();
  });

  // —— 列表行的点击：单击打开，⌘ 点选加减，⇧ 连选；正在选字时不当成点击
  function rowClick(e, id) {
    if (getSelection().toString().trim() && e.target.closest('.selectable')) return;
    if (e.metaKey || e.ctrlKey) { S.select(id, 'toggle', SH.order); return; }
    if (e.shiftKey) { S.select(id, 'range', SH.order); getSelection().removeAllRanges(); return; }
    S.select(id, 'single', SH.order);
    SH.open(id);
  }

  // —— 触控板两指横划：往右划返回、往左划前进（和浏览器一样），整个窗口都能划。
  //    手指下面的东西自己能左右滚（小红书多图、宽表格）时先让它滚，滚到头才算；划的时候窗口边上冒出一个圆形箭头跟着手指走，
  //    划够了变实心、马上跳，没划够就缩回去。原来行上的「右扫标星、左扫删除」去掉了：没有二次确认，容易误删
  function swipeNav() {
    const FULL = 140;   // 划多远算数
    const tip = h('div', { class: 'swipe-nav' }, h('span', { class: 'sn-back' }, icon('back', 'lg')), h('span', { class: 'sn-fwd' }, icon('forward', 'lg')));
    document.body.append(tip);
    const scrollsX = (el, dx) => {
      for (; el && el !== document.body; el = el.parentElement) {
        if (!/(auto|scroll)/.test(getComputedStyle(el).overflowX) || el.scrollWidth <= el.clientWidth + 1) continue;
        if (dx < 0 ? el.scrollLeft > 0 : el.scrollLeft + el.clientWidth < el.scrollWidth - 1) return true;
      }
      return false;
    };
    const swipe = HM.oneSwipe({
      name: '窗口返回',
      restartDuringMomentum: false,   // 返回误触一次会退整页；惯性里一律不另算一次
      cooldownAfterEnd: 300,          // 手停稳后还缓 300ms，避免尾巴又起一划
      beginGesture: e => {            // 窗口只在没有浮层、能返回/前进、子元素不横滚时开始并接管这次划动
        // 不靠 defaultPrevented：Chrome 第一帧没拦住时，同一次划动后面的 wheel 都不可取消。
        const ownsSwipe = e.target.closest && e.target.closest('[data-swipe="own"]');
        if (Math.abs(e.deltaX) <= Math.abs(e.deltaY) * 1.3 || Math.abs(e.deltaX) < 2) return null;
        if (document.querySelector('.sheet-wrap, .palette-wrap, .menu, .popover') || document.body.classList.contains('dragging') || ownsSwipe || scrollsX(e.target, e.deltaX)) return null;
        const dir = e.deltaX < 0 ? 'back' : 'forward';
        return SH.canGo(dir) ? { dir, x: 0, went: false } : null;
      },
      onStart: cur => { tip.classList.remove('back', 'forward', 'armed'); tip.classList.add(cur.dir, 'on'); },
      onWheel: (cur, e) => {
        e.preventDefault();
        if (cur.went) return;
        cur.x = Math.max(0, cur.x + (cur.dir === 'back' ? -e.deltaX : e.deltaX));
        tip.style.setProperty('--p', Math.min(1, cur.x / FULL));
        if (cur.x < FULL) return;
        // 划够了马上跳，不等松手：浏览器里看不出手指什么时候离开，等惯性停下要多等半秒到一秒多
        cur.went = true; tip.classList.add('armed');
        cur.dir === 'back' ? SH.back() : SH.forward();
        setTimeout(retract, 120);
      },
      onEnd: cur => { if (!cur.went) retract(); }
    });
    addEventListener('wheel', e => {
      if (e.defaultPrevented || e.ctrlKey) return;
      swipe(e);
    }, { passive: false });
    const retract = () => { tip.classList.remove('on'); tip.style.setProperty('--p', 0); };
  }

  // —— 框选：在列表空白处按下拖动
  function marquee(scroller, rowSel) {
    scroller.addEventListener('mousedown', e => {
      if (e.button !== 0 || e.target.closest(rowSel) || e.target.closest('button, a, input, .tb, .no-marquee')) return;
      const box = h('div', { class: 'marquee' }); document.body.append(box);
      const x0 = e.clientX, y0 = e.clientY, base = e.metaKey ? new Set(S.sel.ids) : new Set();
      const mv = ev => {
        const l = Math.min(x0, ev.clientX), t = Math.min(y0, ev.clientY), w = Math.abs(ev.clientX - x0), ht = Math.abs(ev.clientY - y0);
        Object.assign(box.style, { left: l + 'px', top: t + 'px', width: w + 'px', height: ht + 'px' });
        if (w < 4 && ht < 4) return;
        const hit = new Set(base);
        scroller.querySelectorAll(rowSel).forEach(r => { const b = r.getBoundingClientRect(); if (b.bottom > t && b.top < t + ht && b.right > l && b.left < l + w) hit.add(r.dataset.id); });
        S.sel.ids = hit; S.sel.base = new Set(hit); S.sel.cursor = [...hit][0] || null; S.emit('sel');
      };
      const up = () => { box.remove(); removeEventListener('mousemove', mv); removeEventListener('mouseup', up); };
      addEventListener('mousemove', mv); addEventListener('mouseup', up);
    });
  }

  // —— 快捷键一览（按 ? 打开）。键帽里只放键：「↑ ↓ 或 J K」是四个键帽中间夹一个「或」，「⌘ 点按」是一个键帽加「点按」（和系统设置里的写法一样）
  const WORDS = new Set(['或', '点按', '–']), caps = s => s.split(' ').map(w => WORDS.has(w) ? h('span', { class: 'keys-word' }, w) : h('kbd', {}, w));
  SH.shortcuts = () => {
    const rows = [['移动', '↑ ↓ 或 J K'], ['打开 / 关上详情', '空格'], ['标星', 'S'], ['放进分类', 'T'], ['进知识库', 'L'], ['标为未读 / 已读', 'U'], ['在浏览器打开原帖 / 原文', 'O'], ['复制路径给 AI', '⌘C'], ['移到废纸篓', '⌘⌫'], ['撤销', '⌘Z'],
      ['全选', '⌘A'], ['多选', '⌘ 点按'], ['连选', '⇧ 点按'], ['在这一页里搜', '⌘F'], ['搜索全部内容', '⇧⌘F'], ['返回上一页（回到原来看到的那一条）', '⌘['], ['前进（撤回刚才的返回）', '⌘]'], ['到处找、直接执行', '⌘K'], ['显示或隐藏侧栏', '⌥⌘S'], ['铺满窗口阅读', '⇧⌘↩'], ['按侧栏顺序切换（知识库、各来源）', '⌘1 – ⌘9'], ['设置', '⌘,']];
    const s = HM.sheet([h('div', { class: 'sheet-head' }, h('div', { class: 'sheet-title' }, '键盘快捷键')),
      h('div', { class: 'sheet-body' }, h('div', { class: 'keys' }, rows.map(([a, b]) => h('div', { class: 'keys-row' }, h('span', {}, a), h('span', { class: 'keys-k' }, caps(b)))))),
      h('div', { class: 'sheet-foot' }, h('span', { class: 'grow muted' }, '触控板：两指往右划返回，往左划前进'), h('button', { class: 'btn primary', onclick: () => s.close() }, '好'))], { width: 520 });
  };

  // 侧栏底部「AI 正在整理 / 抓取失败」点开：列出是哪几条，点一条去看它；失败的直接在这里重试；最下面去设置里的本地处理
  function tasksMenu(anchor) {
    const of = p => S.C.items.filter(i => i.proc === p), run = of('running'), bad = of('failed');
    const row = (it, what) => ({ icon: S.source(it.source).ic, label: (it.title || it.text || '').split('\n')[0], value: `${S.source(it.source).n} · ${what}`, onClick: () => HM.go(S.source(it.source).n, [], { d: it.id, nav: 'root' }) });
    menu(anchor, [run.length ? { head: `AI 正在整理 ${run.length} 条` } : null, ...run.map(it => row(it, '正在整理')),
      bad.length ? { head: `${bad.length} 条抓取失败` } : null, ...bad.map(it => row(it, '评论区抓取失败')),
      bad.length ? { label: bad.length > 1 ? `全部重新抓取（${bad.length} 条）` : '重新抓取', icon: 'retry', onClick: () => retry(bad.map(i => i.id)) } : null,
      { sep: true }, { label: '本地处理设置…', icon: 'gear', onClick: () => HM.go('设置', ['本地处理'], { nav: 'root' }) }], { width: 300 });
  }
  // ⌘Z 以后说撤了哪一步、是哪条；撤回来的那条不在眼前的列表里（在别的来源、在废纸篓里），给一个「去看看」
  function undone(u) {
    const id = (u.ids || []).find(i => S.item(i) && !SH.order.includes(i)), it = id && S.item(id);
    toast('已撤销：' + u.label, { ic: 'retry', action: it ? { label: '去看看', onClick: () => HM.go(S.source(it.source).n, it.trashed ? ['废纸篓'] : [], { d: id }) } : null });
  }
  const retry = ids => S.retry(ids, () => toast(ids.length > 1 ? `${ids.length} 条重新抓取完成` : '重新抓取完成'));

  window.ACT = { targets, tasksMenu, retry, trashNote, star, copy, trash, purge, toggleRead, ingest, openOriginal, origName, origLabel, catPicker, moreMenu, contextMenu, buttons, selectionToolbar, stackView, rowClick, swipeNav, marquee, itemsFor };
})();

// 两指横划返回前进；列表上的框选（列表容器是外壳建好的，换页时不会重建）
ACT.swipeNav();
ACT.marquee(SH.listScroll, '[data-id]');
