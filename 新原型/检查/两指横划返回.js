// 触控板两指横划：往右划返回、往左划前进，划够了才算；竖着滚为主的不算；同一列表里换着看不算一步；⌘[ ⌘] 和 ‹ 按钮走同一条路
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const L = () => SH.listScroll;
  const ws = () => t.hash().split(/[/?]/)[1];

  await t.swipe(L(), -20, 10);
  t.eq(ws(), 'X', '一开始没有可退的，往右划不动');
  await t.nav('公众号', 800);
  let mid = '';
  for (let k = 0; k < 10; k++) { L().dispatchEvent(new WheelEvent('wheel', { deltaX: -20, deltaY: 0, bubbles: true, cancelable: true })); await w(16); if (k === 5) mid = $('.swipe-nav').className; }
  await w(660);
  t.ok(mid.includes('back') && mid.includes('on'), '划着时窗口左边冒出返回箭头', mid);
  t.eq(ws(), 'X', '往右划够了，退回 X');
  await t.swipe(L(), 20, 10);
  t.eq(ws(), '公众号', '往左划，前进回公众号');
  await t.swipe(L(), -10, 6);
  t.eq(ws(), '公众号', '只划了一点点，不算');
  for (let k = 0; k < 8; k++) { L().dispatchEvent(new WheelEvent('wheel', { deltaX: -6, deltaY: 30, bubbles: true, cancelable: true })); await w(16); }
  await w(500);
  t.eq(ws(), '公众号', '斜着往下滚（竖着为主）不算横划');
  await t.swipe(L(), -20, 10);

  // 连续两层历史：划够后继续来的惯性只能退一页；手停稳后 300ms 内的下一下也不能误当新划。
  await t.nav('公众号', 800); await t.nav('小红书', 800);
  for (let k = 0; k < 10; k++) { L().dispatchEvent(new WheelEvent('wheel', { deltaX: -20, deltaY: 0, bubbles: true, cancelable: true })); await w(16); }
  await w(250);
  t.eq(ws(), '公众号', '一划的惯性尾巴没有再退第二页');
  L().dispatchEvent(new WheelEvent('wheel', { deltaX: -20, deltaY: 0, bubbles: true, cancelable: true })); await w(80);
  t.eq(ws(), '公众号', '手停后冷却的 300ms 内，下一下不开始新的返回');
  await t.nav('X', 800);

  const ids = SH.order.slice(0, 3); SH.open(ids[1]); await w(400); SH.open(ids[2]); await w(400);
  L().querySelector('.tw .tw-avatar').click(); await w(800);
  t.ok(/^#\/X\/作者\//.test(t.hash()), '点头像进作者页', t.hash());
  t.eq(($('.tb-list [title^="返回"]') || {}).title, '返回 全部推文 ⌘[', '作者页左上角有 ‹ 返回全部推文');
  await t.key('[', { metaKey: true }, 800);
  t.ok(/^#\/X(\?|$)/.test(t.hash()) && t.opened() === ids[2], '⌘[ 退回全部推文，还开着刚才看的那条（换着看第 2、3 条不算一步）', [t.hash(), t.opened()]);
  await t.key(']', { metaKey: true }, 800);
  t.ok(/^#\/X\/作者\//.test(t.hash()), '⌘] 前进回作者页', t.hash());
  await t.swipe(L(), -20, 10);
  t.ok(/^#\/X(\?|$)/.test(t.hash()), '往右划也退回全部推文', t.hash());
  t.eq($$('.row-wrap, .swipe-bg').length, 0, '划完没有残留的东西');
  return t.done();
})()
