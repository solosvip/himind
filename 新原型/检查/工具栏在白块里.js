// 地址：#/X?d=t01
// 普通列表和详情的工具栏放在各自那块白的顶上（照 Craft：标题、按钮和管的那块内容在一起）；设置页则直接放在玻璃内容板上。
// 原来放在白块外面的玻璃上，两组按钮挨着排在顶上，分不清哪组管哪块。吸顶的东西贴着工具栏下沿（工具栏的高算了两遍时，作者目录的筛选框往下多空一截）；
// 「对照」里不再有「工具栏放哪」这一项
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const R = el => { const r = el.getBoundingClientRect(); return { l: Math.round(r.left), r: Math.round(r.right), t: Math.round(r.top), b: Math.round(r.bottom) }; };
  const inside = (a, b) => a.l >= b.l && a.r <= b.r && a.t >= b.t && a.b <= b.b;
  const shown = tb => [...tb.querySelectorAll('.tb-h, .cap, .tb-right > *')].filter(e => e.offsetParent && e.getBoundingClientRect().width);
  const full = async on => { if ((t.detail() === 'full') !== on) { SH.toggleFull(); await w(900); } };
  const look = (lbl, panes) => {
    for (const [tb, sc, name] of panes) {
      const b = R($(sc)), ps = shown($(tb));
      t.ok(ps.length && ps.every(p => inside(R(p), b)), `${lbl}：${name}工具栏的标题和按钮都在${name}那块白里`, { block: b, out: ps.filter(p => !inside(R(p), b)).map(p => [p.className, R(p)]) });
      t.eq(R($(tb)).t, b.t, `${lbl}：${name}工具栏那一条从白块的顶上开始（白块不是从工具栏下面才开始）`);
    }
  };
  const lookGlass = () => {
    const b = R($('.list-scroll')), ps = shown($('.tb-list'));
    t.ok(ps.length && ps.every(p => inside(R(p), b)), '设置：列表工具栏的标题和按钮都在玻璃内容板里', { panel: b, out: ps.filter(p => !inside(R(p), b)).map(p => [p.className, R(p)]) });
    t.eq(R($('.tb-list')).t, b.t, '设置：工具栏那一条从玻璃内容板顶上开始（不再从一块白板顶上开始）');
  };
  const both = [['.tb-list', '.list-scroll', '列表'], ['.tb-detail', '.detail-scroll', '详情']];
  look('分栏', both);
  t.eq(R($('.list-scroll')).t - R($('.stage')).t, t.px('--block-inset'), '白块离内容板顶上留一圈边，和左右下一样');
  SH.toggleScope(); await w(900);
  look('侧栏收起', both);
  await full(true);
  look('铺满窗口', [both[1]]);
  await full(false); SH.toggleScope(); await w(900);
  await t.go('#/设置/AI 模型', 900);
  lookGlass();

  const TB = t.px('--toolbar-h', SH.win), top = (el, sc) => Math.round(el.getBoundingClientRect().top - sc.getBoundingClientRect().top);
  await t.go('#/X/作者', 1100);
  SH.listScroll.scrollTop = 1500; await w(400);
  t.eq(top($('.dir-filter'), SH.listScroll), TB, '作者目录：滚下去以后筛选框吸在工具栏下沿，不多空一截');
  await t.go('#/知识库?d=k05', 1200); await full(true);
  SH.detailScroll.scrollTop = 1200; await w(400);
  t.eq(top($('.detail-box .entry-toc'), SH.detailScroll), TB + t.px('--sp-16'), '长文目录：滚下去以后停在工具栏下面 16');
  await full(false);

  const btn = $$('.sb button').find(b => (b.title || '').startsWith('对照'));
  btn.click(); await w(500);
  const txt = ($('.cmp') || {}).textContent || '';
  t.ok(txt.includes('窗口') && txt.includes('桌面') && !txt.includes('分成两块') && !txt.includes('连成一块') && !txt.includes('工具栏') && !txt.includes('放在玻璃上') && !txt.includes('临时'), '「对照」里只剩窗口和桌面，没有已定下来的对照项', txt.slice(0, 80));
  await t.key('Escape', {}, 400);
  return t.done();
})()
