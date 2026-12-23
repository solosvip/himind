// 工具栏挤的时候：侧栏收着（红黄绿三个圆点和「显示侧栏」挪到列表的工具栏上）、从别处跳进来带着返回按钮、开着详情（列表栏 648）——
// 按钮上的字不折行、不被挤出工具栏；「文件」的排序按钮只放图标（两个图标之间留开空隙），点一下在「按添加时间 / 按文件名」之间换；标题挤不下时以「…」结尾，不从字中间切断
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  // 按钮里的字占几行（不算图标）：按钮本身是定高的，量按钮高度看不出字被挤成了几行
  const lines = el => { const r = document.createRange(), tops = new Set(); [...el.childNodes].filter(n => n.nodeType === 3 && n.textContent.trim()).forEach(n => { r.selectNodeContents(n); [...r.getClientRects()].forEach(x => tops.add(Math.round(x.top))); }); return tops.size; };
  const squeezed = () => {
    const edge = $('.tb-list').getBoundingClientRect();
    const wrapped = $$('.tb-list button').filter(b => lines(b) > 1).map(b => `「${b.textContent.trim()}」折成 ${lines(b)} 行`);
    const out = $$('.tb-list .tb-title, .tb-list .tb-right > *').filter(x => { const r = x.getBoundingClientRect(); return r.width && (r.left < edge.left - .5 || r.right > edge.right + .5); }).map(x => x.className + ' 伸出工具栏');
    return [...wrapped, ...out];
  };
  const title = () => $('.tb-list .tb-h .ell');
  const sortBtn = () => $('.tb-list .fl-sort');
  const glyph = n => icon(n).querySelector('svg').innerHTML;
  const now = () => { const g = sortBtn() && sortBtn().querySelector('.fl-sort-now svg'); return g ? g.innerHTML : null; };   // 后面那个图标现在画的是什么
  // 两个图标之间按笔画算的空隙：各个形状的外框（不含笔画）拼起来，再减去两边各半个笔画宽；顺带记下按钮多宽
  const ink = svg => { const rs = [...svg.querySelectorAll('path, rect, circle')].map(e => e.getBoundingClientRect()); return { l: Math.min(...rs.map(r => r.left)), r: Math.max(...rs.map(r => r.right)) }; };
  const gap = () => { const [a, b] = sortBtn().querySelectorAll('svg'), stroke = t.px('stroke-width', a) * a.getBoundingClientRect().width / 24; return [+(ink(b).l - ink(a).r - stroke).toFixed(1), sortBtn().offsetWidth]; };

  SH.toggleScope(); await w(900);
  await t.key('k', { metaKey: true }, 600);
  const inp = $('.palette-input'); inp.value = 'Obsidian'; inp.dispatchEvent(new Event('input', { bubbles: true })); await w(600);
  await t.key('Enter', {}, 1300, inp);
  t.ok($('.tb-list .tb-sbback').getBoundingClientRect().width > 0 && !!$('.tb-list .cap-btn[title^="返回"]') && t.detail() === 'split',
    '最挤的情况：侧栏收着、⌘K 打开一篇 MD 进了「文件」，带返回按钮、开着详情', [t.hash(), t.detail()]);
  t.ok(sortBtn() && !sortBtn().textContent.trim() && sortBtn().querySelectorAll('.ic').length === 2, '「文件」的排序按钮不写字，只放两个图标（排序的箭头 + 现在怎么排）', sortBtn() && sortBtn().textContent);
  t.eq(squeezed(), [], '「文件」工具栏：按钮的字不折行，没有东西伸出工具栏');
  t.ok(title() && title().scrollWidth <= title().clientWidth + 1, '标题「全部文件」完整显示', title() && [title().clientWidth, title().scrollWidth]);

  // 别的来源同样挤的时候也一样（从内容里点进去，带返回按钮）
  const bad = [];
  for (const s of S.SOURCES) { HM.go(s.n); await w(1000); const q = squeezed(); if (q.length) bad.push(`${s.n}：${q.join('、')}`); }
  t.eq(bad, [], '每个来源的工具栏在最挤的时候都不折行、不伸出去');

  // 点一下换排法：后面的图标、悬停说明、列表顺序都跟着换；再点一下换回来
  HM.go('文件'); await w(1000);
  const byTime = [...SH.order], byName = [...byTime].sort((a, b) => S.item(a).file.localeCompare(S.item(b).file, 'zh-Hans-CN', { numeric: true }));
  t.ok(now() === glyph('clock') && sortBtn().title.startsWith('按添加时间排'), '一开始按添加时间排：后面是时钟，悬停写「按添加时间排」', sortBtn().title);
  const byClock = gap();
  sortBtn().click(); await w(900);
  t.eq(SH.order, byName, '点一下：列表按文件名排（A 到 Z，中文按拼音）');
  t.ok(now() === glyph('az') && sortBtn().title.startsWith('按文件名排') && sortBtn().title.includes('点一下改按添加时间'),
    '按钮后面换成 A 在上 Z 在下，悬停写「按文件名排 · 点一下改按添加时间」', sortBtn().title);
  const byAz = gap();
  t.ok(byClock[0] >= 5 && byAz[0] >= 5 && byClock[1] === byAz[1], '排序的箭头和后面的图标之间留开空隙（按笔画算至少 5，不挤在一起）；两种排法按钮一样宽，左边的按钮不跟着挪',
    { '时钟 [空隙, 按钮宽]': byClock, 'A–Z [空隙, 按钮宽]': byAz });
  sortBtn().focus(); sortBtn().dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, detail: 0 })); await w(900);   // detail 0：用键盘按的
  t.eq(SH.order, byTime, '再点一下：换回按添加时间排');
  t.ok(document.activeElement === sortBtn(), '用键盘换的：换完焦点还在排序按钮上', document.activeElement && document.activeElement.className);

  // 标题很长（一个名字很长的分类）：以「…」结尾，按钮照样不折行
  const c = S.addCat('一个名字特别特别长的分类用来看标题挤不下时怎么截');
  S.setCat([S.bySource('file')[0].id], c.id, true);
  HM.go('文件', ['分类', c.id]); await w(1100);
  const el = title();
  t.ok(el && el.scrollWidth > el.clientWidth && getComputedStyle(el).textOverflow === 'ellipsis' && getComputedStyle(el).display !== 'flex',
    '标题挤不下：截短、以「…」结尾（不从字中间切断）', el ? [el.clientWidth, el.scrollWidth, getComputedStyle(el).display] : '没有放字的那一层');
  t.eq(squeezed(), [], '标题很长时，按钮照样不折行、不伸出去');
  return t.done();
})()
