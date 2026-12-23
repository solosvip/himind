// 自己拖进来的视频、文件（PDF、MD），详情工具栏上不写标题（文件名详情里就有）；平台的视频照旧，作者那一行滚上去以后工具栏才写作者
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const title = () => (($('.tb-detail .tb-title') || {}).textContent || '').trim();
  for (const s of ['视频', '文件']) {
    await t.nav(s, 1100);
    for (const id of SH.order.slice(0, 3)) {
      SH.open(id); await w(500);
      t.eq(title(), '', `${s}：「${S.item(id).file}」的详情工具栏上没有标题`);
    }
  }
  await t.nav('YouTube', 1100);
  const tb = $('.tb-detail');
  t.ok(title() !== '' && tb.classList.contains('title-later') && !tb.classList.contains('title-on'), 'YouTube：工具栏照旧有作者，一打开先藏着', [title(), tb.className]);
  return t.done();
})()
