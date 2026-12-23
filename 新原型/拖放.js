/* PROTOTYPE — 拖放：按住一条内容直接拖（在正文文字上要先按住一小会儿，免得和选字冲突）。
   拖起来时缩成一张小卡片跟着光标走；多选时是一叠卡片带数量。能放的地方：分类、侧栏的知识库、新建分类、废纸篓。
   知识库的条目也能拖，只能放到知识库的分类上，是「挪过去」（一个条目只在一个分类里）。
   侧栏收着时，拖一下它会自己弹出来，放完再收回去 */
(function () {
  const { h, put, avatar, toast } = window.HM;
  let d = null;

  document.addEventListener('pointerdown', e => {
    if (e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || d) return;
    const row = e.target.closest('[data-id]');
    if (!row || !row.closest('.list-scroll') || e.target.closest('button, a, input, .x-link, .scrub')) return;
    const onText = !!e.target.closest('.selectable');
    const p = { row, id: row.dataset.id, x0: e.clientX, y0: e.clientY, ok: !onText, started: false };
    if (onText) p.hold = setTimeout(() => { p.ok = true; row.classList.add('lifting'); getSelection().removeAllRanges(); }, 300);
    const move = ev => {
      if (p.started) return follow(ev);
      if (Math.hypot(ev.clientX - p.x0, ev.clientY - p.y0) < 4) return;
      if (!p.ok) return cleanup();
      start(p, ev);
    };
    const up = ev => { if (p.started) drop(ev); cleanup(); };
    function cleanup() { clearTimeout(p.hold); row.classList.remove('lifting'); removeEventListener('pointermove', move, true); removeEventListener('pointerup', up, true); }
    addEventListener('pointermove', move, true); addEventListener('pointerup', up, true);
  });

  function card(id) {
    const it = S.item(id), e = !it && S.entry(id);
    if (e) return h('div', { class: 'dt-card' }, h('div', { class: 'dt-head' }, icon('library', 'md'), h('b', {}, e.dir)), h('div', { class: 'dt-text' }, e.title));
    const a = S.authorInfo(it);
    return h('div', { class: 'dt-card' }, h('div', { class: 'dt-head' }, avatar(a, 'xs'), h('b', {}, a.name)), h('div', { class: 'dt-text' }, (it.title || it.text || '').replace(/\n+/g, ' ').slice(0, 60)));
  }
  function start(p, ev) {
    p.started = true; clearTimeout(p.hold);
    if (!S.sel.ids.has(p.id)) S.select(p.id, 'single', SH.order);
    const ids = S.sel.ids.size > 1 ? S.selected() : [p.id];
    getSelection().removeAllRanges();
    document.body.classList.add('dragging');
    const label = h('div', { class: 'dt-label' });
    const token = h('div', { class: 'drag-token' + (ids.length > 1 ? ' many' : '') }, ids.slice(0, 3).map((id, i) => { const c = card(id); c.style.setProperty('--i', i); return c; }),
      ids.length > 1 ? h('span', { class: 'dt-badge' }, ids.length) : null, label);
    document.body.append(token);
    const r = p.row.getBoundingClientRect();
    d = { ...p, ids, kb: !S.item(p.id), token, label, x: ev.clientX, y: ev.clientY, tx: ev.clientX, ty: ev.clientY, target: null, origin: r };
    place(ev.clientX, ev.clientY);
    MO.animate(token, [{ opacity: 0, transform: `translate(${d.x + 14}px, ${d.y + 10}px) scale(.7)` }, { opacity: 1, transform: `translate(${d.x + 14}px, ${d.y + 10}px) scale(1)` }], { d: 'control', ease: 'control' });
    ids.map(SH.rowEl).filter(Boolean).forEach(el => el.classList.add('drag-src'));
    d.peek = setTimeout(() => SH.peekScope(true), 240);
    d.raf = requestAnimationFrame(tick);
    addEventListener('keydown', esc, true);
  }
  // 卡片带一点跟随的惯性，不是死死粘在光标上
  function tick() {
    if (!d) return;
    d.x += (d.tx - d.x) * .38; d.y += (d.ty - d.y) * .38;
    place(d.x, d.y);
    d.raf = requestAnimationFrame(tick);
  }
  const place = (x, y) => { d.token.style.transform = `translate(${x + 14}px, ${y + 10}px)`; };
  function follow(ev) {
    d.tx = ev.clientX; d.ty = ev.clientY;
    const el = document.elementFromPoint(ev.clientX, ev.clientY);
    let t = el && el.closest('[data-drop]');
    if (t && d.kb && !t.dataset.drop.startsWith('kb:')) t = null;   // 知识库的条目只能放到知识库的分类上
    if (t !== d.target) {
      if (d.target) d.target.classList.remove('drop-hover');
      d.target = t;
      if (t) { t.classList.add('drop-hover'); MO.animate(t, [{ transform: 'scale(1)' }, { transform: 'scale(1.02)' }, { transform: 'scale(1)' }], { d: 'control', ease: 'control' }); }
      put(d.label, t ? describe(t.dataset.drop) : '');
      d.token.classList.toggle('has-target', !!t);
    }
  }
  function describe(drop) {
    if (drop.startsWith('cat:')) { const c = S.C.categories.find(x => x.id === drop.slice(4)); return [icon('tag', 'md'), `放进「${c ? c.name : ''}」`]; }
    if (drop.startsWith('kb:')) return d.kb ? [icon('folder', 'md'), `挪到「${drop.slice(3)}」`] : [icon('book', 'md'), `进知识库「${drop.slice(3)}」`];
    return { kb: [icon('book', 'md'), '进知识库'], newcat: [icon('plus', 'md'), '新建分类并放进去'], trash: [icon('trash', 'md'), '移到废纸篓'] }[drop] || '';
  }
  const esc = e => { if (e.key === 'Escape' && d) { e.stopPropagation(); cancel(); } };
  function end() {
    cancelAnimationFrame(d.raf); clearTimeout(d.peek);
    removeEventListener('keydown', esc, true);
    document.body.classList.remove('dragging');
    document.querySelectorAll('.drop-hover').forEach(x => x.classList.remove('drop-hover'));
    document.querySelectorAll('.drag-src').forEach(x => x.classList.remove('drag-src'));
    setTimeout(() => SH.peekScope(false), 650);
    // 松手时别让这一下变成「点开」
    const eat = e => { e.stopPropagation(); e.preventDefault(); };
    addEventListener('click', eat, { capture: true, once: true }); setTimeout(() => removeEventListener('click', eat, true), 0);
    d = null;
  }
  function cancel() {
    const { token, origin } = d;
    MO.flyTo(token, origin, { scaleTo: .9 }).then(() => token.remove());
    end();
  }
  function drop() {
    if (!d.target) return cancel();
    const { token, target, ids, kb } = d, kind = target.dataset.drop;
    const rect = (target.querySelector('.scope-count, .sb-count') || target).getBoundingClientRect();
    MO.flyTo(token, rect).then(() => token.remove());
    end();
    setTimeout(() => kb ? moveTo(kind.slice(3), ids, target) : apply(kind, ids, target), MO.t('control') * .6);
  }
  function moveTo(dir, ids, target) {
    MO.celebrate(target.querySelector('.scope-lead') || target);
    S.moveEntries(ids, dir);
    toast(`已把${ids.length > 1 ? ` ${ids.length} 条` : '这条'}挪到「${dir}」`, { ic: 'folder', action: { label: '撤销', onClick: S.undoer() } });   // 各回各的分类；和 ⌘Z 撤的是同一步
  }
  function apply(kind, ids, target) {
    if (kind.startsWith('cat:')) {
      const cid = kind.slice(4), c = S.C.categories.find(x => x.id === cid);
      const fresh = ids.filter(id => !S.item(id).cats.includes(cid));   // 都已经在里面了就没什么可撤销的
      S.setCat(ids, cid, true); const back = S.undoer();
      const row = document.querySelector(`.scope-row[data-drop="${kind}"]`);
      if (row) { MO.celebrate(row.querySelector('.scope-lead') || row); const n = row.querySelector('.scope-count'); n && MO.animate(n, [{ transform: 'translateY(6px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { d: 'control' }); }
      toast(`已把${S.nameOf(ids)}放进「${c.name}」`, { ic: 'tag', action: fresh.length ? { label: '撤销', onClick: back } : null });
    } else if (kind === 'kb') { MO.celebrate(target.querySelector('.sb-ic') || target); ACT.ingest(ids); }
    else if (kind.startsWith('kb:')) { MO.celebrate(target.querySelector('.scope-lead') || target); HM.ingest(ids[0], ids.length, kind.slice(3)); }
    else if (kind === 'newcat') {
      const c = S.batch('新建分类并放进去', () => { const c = S.addCat('新分类'); S.setCat(ids, c.id, true); return c; });
      HM._renameCat = c.id; S.emit('cats');
    } else if (kind === 'trash') ACT.trash(ids);
  }
  window.DND = { active: () => !!d };
})();
