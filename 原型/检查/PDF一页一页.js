// 地址：#/文件?d=fl01
// PDF：每一页和上面的标题一样宽（正文那一栏），页外面不垫灰底，每页靠一圈阴影从底色上显出来；铺满窗口时也一样——不垫灰底，工具栏照样贴着正文
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const box = el => { const r = el.getBoundingClientRect(); return { x: Math.round(r.left), w: Math.round(r.width), r: Math.round(r.right) }; };
  const col = () => t.inner($('.detail-box .fl-doc'));
  const bg = el => getComputedStyle(el).backgroundColor;
  const full = async on => { if ((t.detail() === 'full') !== on) { SH.toggleFull(); await w(900); } };
  SH.toggleScope(); await w(900);   // 收起侧栏，详情宽得下整栏
  const white = bg($('.detail-pane'));
  for (const mode of ['分栏', '铺满']) {
    await full(mode === '铺满');
    const c = col(), head = box($('.detail-box .fl-head')), pages = $$('.detail-box .pdf-page');
    t.ok(pages.length > 1 && head.x === c.x && head.w === c.w && pages.every(p => box(p).x === c.x && box(p).w === c.w), `${mode}：每一页都和上面的标题一样宽（${c.w}）`, { col: c, head, pages: pages.map(box) });
    t.ok(['rgba(0, 0, 0, 0)', 'transparent'].includes(bg($('.detail-box .pdf-pages'))) && bg($('.detail-pane')) === white, `${mode}：页外面不垫灰底`, { pages: bg($('.detail-box .pdf-pages')), pane: bg($('.detail-pane')), white });
    t.ok(pages.every(p => getComputedStyle(p).boxShadow !== 'none' && bg(p) === white), `${mode}：每一页是白纸，带一圈阴影`, pages.map(p => [bg(p), getComputedStyle(p).boxShadow]));
    const tbL = Math.round($('.tb-detail .tb-left > .cap').getBoundingClientRect().left), tbR = Math.round($('.tb-detail .tb-right').getBoundingClientRect().right);
    t.ok(tbL === c.x && tbR === c.x + c.w, `${mode}：工具栏左右两组按钮贴着正文的两边`, { tbL, tbR, col: c });
  }
  return t.done();
})()
