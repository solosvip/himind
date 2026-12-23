// 窄窗口的推文列表、作者页左右对称：时间轴让出的那条窄道左边也让一样宽（原来只让右边，左 28、右 52）；
// 作者页不到三段时不显示时间轴（只有两条时只剩两根短线，像没画完）
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const sides = () => {
    const p = $('.list-pane').getBoundingClientRect(), tw = $$('.vl-body > .tw')[1];
    return [Math.round(tw.querySelector('.avatar').getBoundingClientRect().left - p.left), Math.round(p.right - tw.lastElementChild.getBoundingClientRect().right)];
  };
  await t.nav('X', 1000);
  const wide = sides();
  t.eq(wide[0], wide[1], '宽窗口：推文列表左右留白一样', wide);
  SH.win.style.width = '900px'; dispatchEvent(new Event('resize')); await w(900);
  SH.close(); await w(800);   // 窄窗口只显示一栏：列表铺满（和真的 900 宽窗口一样）
  t.eq(Math.round($('.list-pane').getBoundingClientRect().width), 588, '900 宽、详情关着：列表这一栏 588 宽');
  const narrow = sides();
  t.eq(narrow[0], narrow[1], '900 宽：推文列表左右留白一样', narrow);
  t.ok(!$('.scrub').hidden, '推文列表有时间轴');
  await t.go('#/X/作者/' + encodeURIComponent(S.query('tweet', {})[0].author), 1200);
  SH.close(); await w(800);
  const p = $('.list-pane').getBoundingClientRect(), b = $('.profile-banner').getBoundingClientRect();
  t.eq(Math.round(b.left - p.left), Math.round(p.right - b.right), '900 宽：作者页横幅左右离白块一样远');
  const segs = new Set(S.query('tweet', { scope: 'author', id: S.query('tweet', {})[0].author }).map(i => i.saved.slice(0, 10))).size;
  if (segs < 3) t.ok(!$('.scrub') || $('.scrub').hidden, `作者页只有 ${segs} 段：不显示时间轴`);
  SH.win.style.width = ''; dispatchEvent(new Event('resize')); await w(600);
  return t.done();
})()
