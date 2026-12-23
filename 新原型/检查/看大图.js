// 看大图：推文、小红书、Instagram 详情里的图点了都能放大看；看大图时窗口按钮（红黄绿）照样在最上面；竖的图放大后还是竖的，不被裁成横的
(async () => {
  const t = 检查工具(), { $, w } = t;
  const above = () => { const q = $('.qv'), tr = $('.win > .traffic'); return !!q && q.parentElement === SH.win && +getComputedStyle(q).zIndex < +getComputedStyle(tr).zIndex; };
  await t.nav('X', 1000);
  const cell = $('.detail-box .tw-media-cell'); cell.click(); await w(700);
  t.ok($('.qv'), 'X：点推文里的图，放大来看');
  t.ok(above(), 'X：看大图时窗口按钮还在最上面，没被盖住');
  await t.key('Escape', {}, 600, document);
  t.ok(!$('.qv'), '按 Esc 关掉');
  for (const n of ['小红书', 'Instagram']) {
    await t.nav(n, 1000);
    const it = S.item(SH.current()), m = it.images[0];
    $('.detail-box .xd-slide').click(); await w(700);
    t.ok($('.qv') && above(), `${n}：点详情里的图，放大来看，窗口按钮在最上面`);
    const q = $('.qv-img'), big = q && q.src.match(/\/(\d+)\/(\d+)$/);
    t.ok(big && Math.abs(big[1] / big[2] - m.w / m.h) < .02, `${n}：放大的图和原图一样的比例（${m.w}×${m.h}）`, big && big.slice(1));
    if (q) await t.key('Escape', {}, 600, document);
  }
  return t.done();
})()
