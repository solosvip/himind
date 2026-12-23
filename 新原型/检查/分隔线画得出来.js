// 列表每条之间的分隔线真的画得出来：原来线是 0.5 高的背景条，行的下边落在整数位置上时浏览器不画，
// 公众号、知识库、网页列表的线全没了（截图里量过）。现在背景条至少 1 高（上半透明、下半是线色，画出来还是一根细线）
(async () => {
  const t = 检查工具(), { $$ } = t;
  for (const ws of ['公众号', '知识库', 'X', '网页']) {
    await t.nav(ws, 1000);
    const rows = $$('.list-scroll :is(.tw, .ar, .kb-row, .sr)').filter(e => !e.matches('.sel, .open') && !(e.nextElementSibling && e.nextElementSibling.matches('.sel, .open')));
    const thin = rows.map(e => parseFloat(getComputedStyle(e).backgroundSize.split(' ').pop())).filter(px => !(px >= 1));
    t.ok(rows.length > 2 && thin.length === 0, `${ws}：分隔线的背景条至少 1 高（${rows.length} 条）`, thin.slice(0, 3));
  }
  return t.done();
})()
