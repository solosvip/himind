// 地址：#/文件?d=fl01
// PDF：每一页和上面的标题一样宽（正文那一栏），页外面不垫灰底、就是纸（详情直接写在纸上），每页是一张白纸、靠一圈阴影从纸上显出来；铺满窗口时也一样——不垫灰底，工具栏照样贴着正文
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const box = el => { const r = el.getBoundingClientRect(); return { x: Math.round(r.left), w: Math.round(r.width), r: Math.round(r.right) }; };
  const col = () => t.inner($('.detail-box .fl-doc'));
  const bg = el => getComputedStyle(el).backgroundColor;
  const full = async on => { if ((t.detail() === 'full') !== on) { SH.toggleFull(); await w(900); } };
  SH.toggleScope(); await w(900);   // 收起侧栏，详情宽得下整栏
  const block = () => $('.detail-scroll'), CLEAR = ['rgba(0, 0, 0, 0)', 'transparent'], WHITE = 'rgb(255, 255, 255)';
  for (const mode of ['分栏', '铺满']) {
    await full(mode === '铺满');
    const c = col(), head = box($('.detail-box .fl-head')), pages = $$('.detail-box .pdf-page');
    t.ok(pages.length > 1 && head.x === c.x && head.w === c.w && pages.every(p => box(p).x === c.x && box(p).w === c.w), `${mode}：每一页都和上面的标题一样宽（${c.w}）`, { col: c, head, pages: pages.map(box) });
    t.ok([$('.detail-box .pdf-pages'), block(), $('.detail-pane')].every(el => CLEAR.includes(bg(el))), `${mode}：页外面就是纸，不垫灰底、也不垫白块`, { pages: bg($('.detail-box .pdf-pages')), scroll: bg(block()), pane: bg($('.detail-pane')) });
    if (mode === '铺满') { const b = block().getBoundingClientRect(), st = $('.stage').getBoundingClientRect(); t.ok(b.width > st.width - 40, '铺满：详情整块铺满内容板，不缩成一张纸', [Math.round(b.width), Math.round(st.width)]); }
    t.ok(pages.every(p => getComputedStyle(p).boxShadow !== 'none' && bg(p) === WHITE), `${mode}：每一页是一张白纸，带一圈阴影浮在纸上`, pages.map(p => [bg(p), getComputedStyle(p).boxShadow]));
    const e = t.tbEdges($('.detail-box .fl-doc'));
    t.ok(e.tbL === e.L && e.tbR === e.R, `${mode}：工具栏左右两组按钮贴着页的两边（左边让开窗口按钮）`, e);
  }
  return t.done();
})()
