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
    if (btn) { const ic = btn.querySelector('.ic'); const old = ic.innerHTML; ic.replaceWith(icon('check', +btn.dataset.size || 17)); btn.classList.add('done'); setTimeout(() => { btn.classList.remove('done'); const cur = btn.querySelector('.ic'); const n = icon('copy', +btn.dataset.size || 17); cur.replaceWith(n); }, 1300); }
    toast(ids.length > 1 ? `已复制 ${ids.length} 条的文件路径，粘贴给 AI 就能读` : '已复制文件路径，粘贴给 AI 就能读', { ic: 'copy' });
  }
  // 移到废纸篓：行先淡出、高度收起，下面的行跟着合拢；不弹确认，⌘Z 可以撤销
  function trash(ids, restore = false) {
    if (!ids.length) return;
    const rows = ids.map(rowOf).filter(Boolean);
    const done = () => { S.setTrash(ids, !restore); if (S.sel.ids.size) S.clearSel(); if (ids.includes(SH.current())) SH.close(); };
    if (!rows.length || MO.reduced()) return done();
    rows.forEach(r => { r.style.overflow = 'hidden'; MO.animate(r, [{ opacity: 1, height: r.offsetHeight + 'px' }, { opacity: 0, height: '0px' }], { d: 'control', ease: 'out', fill: 'forwards' }); });
    setTimeout(done, MO.t('control'));
  }
  const toggleRead = ids => { if (!ids.length) return; const v = !ids.every(id => S.item(id).read); S.setRead(ids, v); };
  const ingest = ids => { if (ids.length) HM.ingest(ids[0], ids.length); };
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
          h('span', { class: 'pick-check ' + s }, s === 'on' ? icon('check', 13) : s === 'mixed' ? h('i') : null), icon('tag', 15), h('span', { class: 'grow' }, c.name), h('span', { class: 'pick-n' }, S.catCount('tweet', c.id) || ''));
        }),
        q && !exact ? h('button', { class: 'pick-row new' + (cur === shown.length ? ' hi' : ''), onclick: () => { const c = S.addCat(q); S.setCat(ids, c.id, true); input.value = ''; q = ''; draw(); toast(`已新建分类「${c.name}」并放进去`); } },
          h('span', { class: 'pick-check' }, icon('plus', 13)), h('span', { class: 'grow' }, `新建分类「${q}」`)) : null);
    }
    draw();
    const p = popover(anchor, [h('div', { class: 'field pick-field' }, icon('search', 14), input), list, h('div', { class: 'pick-foot' }, ids.length > 1 ? `对选中的 ${ids.length} 条生效` : '勾选立即生效，可以放进多个分类')], { width: 260 });
    setTimeout(() => input.focus(), 30);
    return p;
  }

  // —— 更多菜单与右键菜单：同一套内容
  function itemsFor(ids) {
    const it = S.item(ids[0]), n = ids.length, many = n > 1;
    const allStar = ids.every(id => S.item(id).starred), allRead = ids.every(id => S.item(id).read);
    const one = !many && it;
    return [
      one ? { label: '打开', shortcut: '空格', onClick: () => SH.open(ids[0]) } : null,
      one ? { label: origLabel(it), shortcut: 'O', onClick: () => openOriginal(ids) } : null,
      one && S.source(it.source).authorTitle ? { label: `打开${S.source(it.source).authorWord}页`, onClick: () => HM.go(S.source(it.source).n, ['作者', it.author]) } : null,
      one ? { sep: true } : null,
      { label: allRead ? '标为未读' : '标为已读', shortcut: 'U', onClick: () => toggleRead(ids) },
      { label: allStar ? '取消标星' : '标星', shortcut: 'S', onClick: () => star(ids) },
      { label: '放进分类…', shortcut: 'T', onClick: () => catPicker(rowOf(ids[0]) || document.querySelector('.tb-list .tb-right') || document.body, ids) },
      { label: it && it.kb && !many ? '查看知识库条目' : '进知识库…', shortcut: 'L', onClick: () => it && it.kb && !many ? HM.go('知识库', [], { d: it.kb }) : ingest(ids) },
      { label: many ? `复制 ${n} 条的路径给 AI` : '复制路径给 AI', shortcut: '⌘C', onClick: () => copy(ids) },
      { sep: true },
      it && it.trashed ? { label: '从废纸篓放回', onClick: () => trash(ids, true) } : { label: many ? `把 ${n} 条移到废纸篓` : '移到废纸篓', shortcut: '⌘⌫', danger: true, onClick: () => trash(ids) },
    ].filter(Boolean);
  }
  const moreMenu = (anchor, ids) => menu(anchor, itemsFor(ids), { width: 236, align: 'end' });
  function contextMenu(e, id) {
    e.preventDefault();
    if (!S.sel.ids.has(id)) S.select(id, 'single', SH.order);
    menu({ x: e.clientX, y: e.clientY }, itemsFor(targets(id)), { width: 236 });
  }

  // —— 行内和工具栏用的五个常用按钮
  function buttons(id, { size = 18, cap = false } = {}) {
    const it = S.item(id);
    const b = (act, ic, title, fn, on) => h('button', { class: (cap ? 'cap-btn ' : 'act ') + act + (on ? ' on' : ''), title, dataset: { act, size }, onclick: e => { e.stopPropagation(); fn(e.currentTarget); } }, icon(ic, size));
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
    return { t: `已选 ${n} 条`, n: '', tip: '按住 ⌘ 继续点选 · Esc 取消',
      r: [h('div', { class: 'cap' }, cb('star', '标星 S', () => star(S.selected())), cb('tag', '放进分类 T', b => catPicker(b, S.selected())), cb('book', '进知识库 L', () => ingest(S.selected())), cb('copy', '复制路径给 AI ⌘C', b => copy(S.selected(), b)), cb('trash', '移到废纸篓 ⌘⌫', () => trash(S.selected()))),
        h('div', { class: 'cap' }, h('button', { class: 'cap-btn txt', onclick: () => S.clearSel() }, '取消'))] };
  }
  function stackView(box, ids) {
    const items = ids.map(S.item).filter(Boolean);
    const card = (it, i) => { const a = S.authorInfo(it); return h('div', { class: 'stack-card', style: { '--i': i } }, h('div', { class: 'stack-head' }, HM.avatar(a, 'xs'), h('b', {}, a.name), h('span', { class: 'muted' }, HM.ago(it.saved))), h('div', { class: 'stack-text' }, (it.title || it.text || '').slice(0, 90))); };
    put(box, h('div', { class: 'stack' },
      h('div', { class: 'stack-cards' }, items.slice(0, 3).reverse().map((it, i, arr) => card(it, arr.length - 1 - i))),
      h('div', { class: 'stack-t' }, `已选 ${items.length} 条`),
      h('div', { class: 'stack-s' }, '可以一起标星、放进分类、进知识库，或者一次复制给 AI'),
      h('div', { class: 'stack-actions' },
        h('button', { class: 'btn', onclick: () => star(ids) }, icon('star', 15), '标星'), h('button', { class: 'btn', onclick: e => catPicker(e.currentTarget, ids) }, icon('tag', 15), '放进分类'),
        h('button', { class: 'btn', onclick: () => ingest(ids) }, icon('book', 15), '进知识库'), h('button', { class: 'btn primary', onclick: e => copy(ids) }, icon('copy', 15), '复制给 AI'))));
  }

  // —— 键盘（正式版这些快捷键也挂在系统菜单里）
  const typing = e => e.target.closest && e.target.closest('input, textarea, [contenteditable]');
  function move(step) {
    const order = SH.order; if (!order.length) return;
    let i = order.indexOf(S.sel.cursor || SH.current());
    i = i < 0 ? 0 : Math.max(0, Math.min(order.length - 1, i + step));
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
    if (cmd && k.toLowerCase() === 'z') { e.preventDefault(); const l = S.undo(); if (l) toast('已撤销：' + l, { ic: 'retry' }); return; }
    if (cmd && k.toLowerCase() === 'a') { e.preventDefault(); if (SH.order.length) { S.sel.ids = new Set(SH.order); S.sel.cursor = SH.order[0]; S.emit('sel'); } return; }
    if (cmd && k.toLowerCase() === 'c') { if (getSelection().toString()) return; e.preventDefault(); copy(ids); return; }
    if (cmd && (k === 'Backspace' || k === 'Delete')) { e.preventDefault(); trash(ids); return; }
    if (cmd && e.altKey && k.toLowerCase() === 's') { e.preventDefault(); SH.toggleScope(); return; }
    if (cmd && e.shiftKey && k === 'Enter') { e.preventDefault(); SH.toggleFull(); return; }
    if (cmd && k === '[') { e.preventDefault(); SH.back(); return; }
    if (cmd && k === ']') { e.preventDefault(); SH.forward(); return; }
    if (cmd && k === ',') { e.preventDefault(); HM.go('设置', [], { nav: 'root' }); return; }
    if (cmd && /^[1-9]$/.test(k)) { e.preventDefault(); const ws = SH.navOrder()[+k - 1]; if (ws) SH.goSource(ws); return; }
    if (cmd || e.altKey) return;
    if (k === 'ArrowDown' || k === 'j') { e.preventDefault(); move(1); }
    else if (k === 'ArrowUp' || k === 'k') { e.preventDefault(); move(-1); }
    else if (k === ' ') { e.preventDefault(); const id = S.sel.cursor || SH.current(); if (SH.isOpen()) SH.close(); else if (id) SH.open(id); }
    else if (k === 'Enter') { const id = S.sel.cursor; if (id) SH.open(id); }
    else if (k === 'Escape') { if (SH.win.dataset.peek === '1') SH.peekScope(false); else if (S.sel.ids.size > 1) S.select(S.sel.cursor, 'single', SH.order); else if (SH.isOpen()) SH.close(); else S.clearSel(); }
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
    const tip = h('div', { class: 'swipe-nav' }, h('span', { class: 'sn-back' }, icon('back', 20)), h('span', { class: 'sn-fwd' }, icon('forward', 20)));
    document.body.append(tip);
    let cur = null, quietTill = 0;
    const scrollsX = (el, dx) => {
      for (; el && el !== document.body; el = el.parentElement) {
        if (!/(auto|scroll)/.test(getComputedStyle(el).overflowX) || el.scrollWidth <= el.clientWidth + 1) continue;
        if (dx < 0 ? el.scrollLeft > 0 : el.scrollLeft + el.clientWidth < el.scrollWidth - 1) return true;
      }
      return false;
    };
    addEventListener('wheel', e => {
      if (e.defaultPrevented || e.ctrlKey) return;
      if (!cur) {
        if (Math.abs(e.deltaX) <= Math.abs(e.deltaY) * 1.3 || Math.abs(e.deltaX) < 2 || performance.now() < quietTill) return;
        if (document.querySelector('.sheet-wrap, .palette-wrap, .menu, .popover') || document.body.classList.contains('dragging') || scrollsX(e.target, e.deltaX)) return;
        const dir = e.deltaX < 0 ? 'back' : 'forward';   // 手指往右划，deltaX 是负的
        if (!SH.canGo(dir)) return;
        cur = { dir, x: 0, t: 0 }; tip.classList.remove('back', 'forward', 'armed'); tip.classList.add(dir, 'on');
      }
      e.preventDefault();
      // 这一划连同手指离开后的惯性，停够 0.16 秒才算完；完之前送来的滚动都吞掉，不会连跳两页、也不会滚动别的东西
      clearTimeout(cur.t); cur.t = setTimeout(end, 160);
      if (cur.went) return;
      cur.x = Math.max(0, cur.x + (cur.dir === 'back' ? -e.deltaX : e.deltaX));
      tip.style.setProperty('--p', Math.min(1, cur.x / FULL));
      if (cur.x < FULL) return;
      // 划够了马上跳，不等松手：浏览器里看不出手指什么时候离开，等惯性停下要多等半秒到一秒多
      cur.went = true; tip.classList.add('armed');
      cur.dir === 'back' ? SH.back() : SH.forward();
      setTimeout(retract, 120);
    }, { passive: false });
    const retract = () => { tip.classList.remove('on'); tip.style.setProperty('--p', 0); };
    function end() { const c = cur; cur = null; quietTill = performance.now() + 300; if (!c.went) retract(); }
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
        S.sel.ids = hit; S.sel.cursor = [...hit][0] || null; S.emit('sel');
      };
      const up = () => { box.remove(); removeEventListener('mousemove', mv); removeEventListener('mouseup', up); };
      addEventListener('mousemove', mv); addEventListener('mouseup', up);
    });
  }

  // —— 快捷键一览（按 ? 打开）
  SH.shortcuts = () => {
    const rows = [['移动', '↑ ↓ 或 J K'], ['打开 / 关上详情', '空格'], ['标星', 'S'], ['放进分类', 'T'], ['进知识库', 'L'], ['标为未读 / 已读', 'U'], ['在浏览器打开原帖 / 原文', 'O'], ['复制路径给 AI', '⌘C'], ['移到废纸篓', '⌘⌫'], ['撤销', '⌘Z'],
      ['全选', '⌘A'], ['多选', '按住 ⌘ 点'], ['连选', '按住 ⇧ 点'], ['在这一页里搜', '⌘F'], ['搜索全部内容', '⇧⌘F'], ['返回上一页（回到原来看到的那一条）', '⌘['], ['前进（撤回刚才的返回）', '⌘]'], ['到处找、直接执行', '⌘K'], ['显示或隐藏侧栏', '⌥⌘S'], ['铺满窗口阅读', '⌘⇧↩'], ['按侧栏顺序切换（知识库、各来源）', '⌘1 – ⌘9'], ['设置', '⌘,']];
    const s = HM.sheet([h('div', { class: 'sheet-head' }, h('div', { class: 'sheet-title' }, '键盘快捷键')),
      h('div', { class: 'sheet-body' }, h('div', { class: 'keys' }, rows.map(([a, b]) => h('div', { class: 'keys-row' }, h('span', {}, a), h('kbd', {}, b))))),
      h('div', { class: 'sheet-foot' }, h('span', { class: 'grow muted' }, '触控板：两指往右划返回，往左划前进'), h('button', { class: 'btn primary', onclick: () => s.close() }, '好'))], { width: 520 });
  };

  window.ACT = { targets, star, copy, trash, toggleRead, ingest, openOriginal, origName, origLabel, catPicker, moreMenu, contextMenu, buttons, selectionToolbar, stackView, rowClick, swipeNav, marquee, itemsFor };
})();

// 两指横划返回前进；列表上的框选（列表容器是外壳建好的，换页时不会重建）
ACT.swipeNav();
ACT.marquee(SH.listScroll, '[data-id]');
