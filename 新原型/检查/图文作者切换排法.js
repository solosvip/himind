// 地址：#/小红书?d=x01
// 小红书、Instagram 在铺满时右栏滑过作者、再退出铺满回到上下排：作者行重新露在工具栏下面，工具栏的作者马上收起，不必再滑一下。
(async () => {
  const t = 检查工具(), { $, w } = t;
  const full = async on => { if ((t.detail() === 'full') !== on) { SH.toggleFull(); await w(900); } };
  const side = () => !!$('.detail-box .xd.side');
  const titleOn = () => $('.tb-detail').classList.contains('title-on');
  const shown = () => {
    const head = $('[data-author-head]').getBoundingClientRect(), toolbar = $('.tb-detail').getBoundingClientRect(), scroll = $('.detail-scroll').getBoundingClientRect();
    return head.top >= toolbar.bottom && head.bottom <= scroll.bottom;
  };

  // 原来的 Instagram 样例右栏不够长，复制一条加长正文，才会经过和小红书相同的「右栏单独滚动」路径。
  const ig = S.item('ig02'), igId = 'ig-author-switch';
  S.addItems([{ ...ig, id: igId, text: '这条检查用的 Instagram 正文足够长，右边那一栏可以一直往下滑。'.repeat(80), comments: [] }]);

  async function switchLayout(source, id, label) {
    await t.go(`#/${source}?d=${id}`, 1200);
    await full(true);
    const panel = $('.detail-box .xd-side');
    t.ok(side() && panel.scrollHeight > panel.clientHeight, `${label}：铺满时左右排，右边作者正文这一栏能单独往下滑`, { side: side(), panel: [panel.scrollHeight, panel.clientHeight] });
    panel.scrollTop = panel.scrollHeight; await w(500);
    t.ok(titleOn(), `${label}：右边滑过作者后，工具栏显示作者`, $('.tb-detail').className);
    await full(false);
    t.ok(!side(), `${label}：退出铺满后回到图在上、字在下`);
    t.ok(shown(), `${label}：退出铺满后作者那一行重新露在工具栏下面`);
    t.ok(!titleOn(), `${label}：作者露出来时工具栏马上收起，不等再滑一下`, $('.tb-detail').className);
  }

  await switchLayout('小红书', 'x01', '小红书');
  await switchLayout('Instagram', igId, 'Instagram');
  return t.done();
})()
