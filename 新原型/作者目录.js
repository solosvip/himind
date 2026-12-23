/* PROTOTYPE — 作者目录：上千位作者也好找。顶部是最常收藏的作者；下面按拼音首字母分组，右边字母条拖着跳；
   筛选支持名字、@账号和拼音首字母（打 gjxam 就能找到「工具箱阿木」）；也能按最近收藏、收藏最多排 */
(function () {
  const { h, put, go, avatar, ago, debounce } = window.HM;
  let sort = '名字';
  // 按名字排：按完整拼音比（和通讯录一样，「阿白…」都在「阿北…」前面，Ada 在 Alex 前面）；首字母只管分组和右边的字母条（原来拿首字母串比，同首字母的交替出现）
  const byName = new Intl.Collator('zh-Hans-CN-u-co-pinyin', { sensitivity: 'base', numeric: true });

  HM.authorDirectory = function (el, api, src, ws, word = '作者') {
    const all = S.authorsOf(src);
    let q = '';
    const input = h('input', { placeholder: `筛选：名字、@账号或拼音首字母，比如 gjxam` });
    const body = h('div', { class: 'dir-body' });
    const index = h('nav', { class: 'dir-index no-marquee pane-float' });
    input.addEventListener('input', debounce(() => { q = input.value.trim().toLowerCase(); draw(); }, 120));
    const seg = api.segmented([['名字', '按名字'], ['最近', '最近收藏'], ['最多', '收藏最多']], sort, v => { sort = v; draw(); });
    api.toolbar({ t: `全部${word}`, n: all.length, r: seg });

    const top = [...all].sort((a, b) => b.count - a.count).slice(0, 12);
    const hero = h('section', { class: 'dir-hero no-marquee' }, h('div', { class: 'dir-h' }, '最常收藏'),
      h('div', { class: 'dir-hero-row' }, top.map(a => h('button', { class: 'dir-hero-card', onclick: () => go(ws, ['作者', a.key]) }, avatar(a, 'lg'), h('b', { class: 'ell' }, a.name), h('span', {}, `${a.count} 条`)))));
    const row = a => h('div', { class: 'dir-row', onclick: () => go(ws, ['作者', a.key]) }, avatar(a, 'md'),
      h('div', { class: 'grow' }, h('div', { class: 'dir-name ell' }, HM.tweet ? HM.tweet.mark(a.name, q) : a.name), a.handle ? h('div', { class: 'dir-handle ell' }, '@' + a.handle) : null),
      // 置顶按钮放在数字左边：不悬停时它是隐藏的，右边的数字才能贴住和工具栏按钮同一条竖线
      h('button', { class: 'dir-pin' + (a.pinned ? ' on' : ''), title: a.pinned ? '取消置顶' : '置顶到侧栏', onclick: e => { e.stopPropagation(); S.pinAuthor(src, a.key, !a.pinned); a.pinned = !a.pinned; e.currentTarget.classList.toggle('on', a.pinned); } }, icon('pin', 'md')),
      h('div', { class: 'dir-meta' }, h('b', {}, `${a.count} 条`), h('span', {}, ago(a.last))));

    function draw() {
      const match = a => !q || a.name.toLowerCase().includes(q) || (a.handle || '').toLowerCase().includes(q) || (a.py || '').includes(q);
      const list = all.filter(match);
      hero.style.display = q ? 'none' : '';
      if (!list.length) { put(body, h('div', { class: 'empty' }, h('div', { class: 'empty-t' }, `没有叫「${q}」的${word}`), h('div', { class: 'empty-s' }, '试试拼音首字母，或者只打名字里的一个字。'))); put(index); return; }
      if (sort === '名字') {
        const groups = new Map();
        list.sort((a, b) => byName.compare(a.name, b.name)).forEach(a => { const L = a.letter || '#'; if (!groups.has(L)) groups.set(L, []); groups.get(L).push(a); });
        const letters = [...groups.keys()].sort((a, b) => a === '#' ? 1 : b === '#' ? -1 : a.localeCompare(b));
        put(body, letters.map(L => h('section', { class: 'dir-sec', id: 'dir-' + L, style: { containIntrinsicSize: `auto ${groups.get(L).length * 52 + 40}px` } }, h('div', { class: 'dir-letter' }, L, h('span', {}, groups.get(L).length)), groups.get(L).map(row))));
        drawIndex(letters);
      } else {
        list.sort(sort === '最近' ? (a, b) => b.last.localeCompare(a.last) : (a, b) => b.count - a.count);
        const chunks = []; for (let i = 0; i < list.length; i += 60) chunks.push(list.slice(i, i + 60));
        put(body, chunks.map(c => h('section', { class: 'dir-sec', style: { containIntrinsicSize: `auto ${c.length * 52}px` } }, c.map(row))));
        put(index);
      }
    }
    // 右边的字母条：点或者按住拖，跳到那一组
    function drawIndex(letters) {
      const all26 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ#'.split('');
      put(index, all26.map(L => h('span', { class: 'dir-idx' + (letters.includes(L) ? '' : ' off'), dataset: { l: L } }, L)));
    }
    const jump = e => {
      const t = document.elementFromPoint(index.getBoundingClientRect().left + 8, e.clientY);
      const L = t && t.dataset && t.dataset.l; if (!L) return;
      index.querySelectorAll('.dir-idx').forEach(x => x.classList.toggle('hi', x.dataset.l === L));
      const sec = body.querySelector('#dir-' + CSS.escape(L)) || [...body.querySelectorAll('.dir-sec')].find(s => s.id > 'dir-' + L);
      if (sec) el.scrollTop = sec.offsetTop - 60;
    };
    index.addEventListener('pointerdown', e => { e.preventDefault(); index.setPointerCapture(e.pointerId); index.classList.add('drag'); jump(e); const mv = ev => jump(ev); index.addEventListener('pointermove', mv); index.addEventListener('pointerup', () => { index.removeEventListener('pointermove', mv); index.classList.remove('drag'); index.querySelectorAll('.hi').forEach(x => x.classList.remove('hi')); }, { once: true }); });

    put(el, h('div', { class: 'dir' }, h('div', { class: 'dir-filter' }, h('label', { class: 'field' }, icon('search', 'md'), input)), hero, body));
    el.parentElement.append(index);
    api.setOrder([]);
    draw();
  };
})();
