// 详情里应用自己加的分区小标题只有一种样式：小红书、Instagram 的「共 N 条评论」，视频的「文字稿」，推文的「评论区」
// 都是 15 半粗黑字（原来评论是 13 灰字、文字稿是 17 黑字），分区上面都空 32
(async () => {
  const t = 检查工具(), { $, w } = t;
  const look = el => { const s = getComputedStyle(el); return [s.fontSize, s.fontWeight, s.color].join(' '); };
  const got = {};
  for (const [ws, sel, sec] of [['小红书', '.xd-cmts-h', '.xd-cmts'], ['Instagram', '.xd-cmts-h', '.xd-cmts'], ['YouTube', '.vd-trans h2', '.vd-trans'], ['X', '.replies-t', null]]) {
    await t.nav(ws, 1000);
    const el = $('.detail-box ' + sel);
    got[ws] = el ? look(el) : '没有';
    if (sec) t.eq(getComputedStyle($('.detail-box ' + sec)).marginTop, '32px', `${ws}：分区上面空 32`);
  }
  t.eq(new Set(Object.values(got)).size, 1, '四处的分区小标题字号、粗细、颜色完全一样', got);
  t.eq(got.X, '15px 600 ' + getComputedStyle($('.detail-box .td, .detail-box .thread') || document.body).color, '和推文详情的「评论区」一样：15 半粗、正文颜色');
  return t.done();
})()
