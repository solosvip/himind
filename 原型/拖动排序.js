/* PROTOTYPE — 拖动排序：侧栏的分类按住那一行直接拖就能换位置，不要把手。按下没挪动就松手，还是「点开」这个分类；
   拖起来时这一行浮起来跟着手上下走，别的行平滑让开；松手落到新位置，Esc 取消。收藏的分类（范围栏.js）和知识库的分类（知识库.js）都用它 */
(function () {
  // blocks()：能排的那几块，按现在的顺序 [{ els }]——一块可以是几行（知识库展开的分类连着它下面的条目）；onDrop(从第几块, 挪到第几块)
  HM.sortable = function (list, { blocks, onDrop }) {
    list.addEventListener('pointerdown', e => {
      if (e.button !== 0 || e.metaKey || e.shiftKey || (window.DND && DND.active())) return;
      const row = e.target.closest('[data-sort]');
      if (!row || !list.contains(row) || e.target.closest('button, input')) return;
      const bs = blocks(), i = bs.findIndex(b => b.els[0] === row); if (i < 0) return;
      const x0 = e.clientX, y0 = e.clientY;
      let on = false, j = i, slot = [], top = [];
      const all = () => bs.flatMap(b => b.els);
      function begin() {
        on = true;
        top = bs.map(b => b.els[0].getBoundingClientRect().top);
        // 每一块占多高：到下一块的顶为止（行间的空隙也算进去），最后一块就是它自己的高
        slot = bs.map((b, k) => k + 1 < bs.length ? top[k + 1] - top[k] : b.els[b.els.length - 1].getBoundingClientRect().bottom - top[k]);
        list.classList.add('sorting');
        bs.forEach((b, k) => b.els.forEach(el => el.classList.add(k === i ? 'sort-lift' : 'sort-shift')));
        getSelection().removeAllRanges();
      }
      // 拖着的那块挪到第 to 块的位置时，它要往下（正）或往上（负）走多少
      const offset = to => to > i ? slot.slice(i + 1, to + 1).reduce((a, b) => a + b, 0) : -slot.slice(to, i).reduce((a, b) => a + b, 0);
      const move = ev => {
        if (!on) { if (Math.hypot(ev.clientX - x0, ev.clientY - y0) < 4) return; begin(); }
        const dy = Math.max(top[0] - top[i], Math.min(ev.clientY - y0, offset(bs.length - 1)));
        bs[i].els.forEach(el => { el.style.transform = `translateY(${dy}px)`; });
        // 往下拖时看它的下边、往上拖时看它的上边，越过别的块的一半就和它换位（块高矮不一时也顺手）
        const y1 = top[i] + dy, y2 = y1 + slot[i];
        j = i;
        for (let k = i + 1; k < bs.length; k++) if (y2 >= top[k] + slot[k] / 2) j = k;
        for (let k = i - 1; k >= 0; k--) if (y1 <= top[k] + slot[k] / 2) j = k;
        bs.forEach((b, k) => { if (k === i) return; const s = i < j && k > i && k <= j ? -slot[i] : j < i && k >= j && k < i ? slot[i] : 0; b.els.forEach(el => { el.style.transform = s ? `translateY(${s}px)` : ''; }); });
      };
      function finish(keep) {
        removeEventListener('pointermove', move, true); removeEventListener('pointerup', up, true); removeEventListener('keydown', esc, true);
        if (!on) return;
        const to = keep ? j : i;
        bs[i].els.forEach(el => { el.classList.replace('sort-lift', 'sort-settle'); el.style.transform = `translateY(${offset(to)}px)`; });
        if (!keep) all().forEach(el => { if (!el.classList.contains('sort-settle')) el.style.transform = ''; });
        // 松手时别让这一下变成「点开」
        const eat = ev => { ev.stopPropagation(); ev.preventDefault(); };
        addEventListener('click', eat, { capture: true, once: true }); setTimeout(() => removeEventListener('click', eat, true), 0);
        setTimeout(() => {
          list.classList.remove('sorting');
          all().forEach(el => { el.classList.remove('sort-shift', 'sort-settle'); el.style.transform = ''; });
          if (to !== i) onDrop(i, to);   // 重画这一栏，新顺序就位
        }, MO.t('control'));
      }
      const up = () => finish(true);
      const esc = ev => { if (ev.key === 'Escape') { ev.stopPropagation(); finish(false); } };
      addEventListener('pointermove', move, true); addEventListener('pointerup', up, true); addEventListener('keydown', esc, true);
    });
  };
})();
