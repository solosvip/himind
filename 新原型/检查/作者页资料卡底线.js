// 作者页资料卡的底线：和推文之间的分隔线一样只画到内容线（原来顶到两边、比选中的灰块还长）；
// 第一条推文选中时这条线藏掉，不出现「一条线压着一块灰」
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  await t.nav('X', 1000);
  await t.go('#/X/作者/' + encodeURIComponent(S.query('tweet', {})[0].author), 1200);
  const p = $('.profile'), first = () => $('.vl-body > .tw');
  const line = () => getComputedStyle(p).backgroundSize;
  first().click(); await w(400);
  t.ok(first().matches('.sel, .open'), '第一条推文选中了');
  t.eq(line(), '0px 0px', '第一条选中时：资料卡的底线藏掉');
  $$('.vl-body > .tw')[1].click(); await w(400);
  const rx = t.px('--row-x'), r = p.getBoundingClientRect(), av = first().querySelector('.avatar').getBoundingClientRect();
  t.eq(line(), `calc(100% - ${2 * rx}px) 1px`, '别的条选中时：底线露出来，两边各缩到内容线');
  t.eq(getComputedStyle(p).backgroundImage, getComputedStyle($('.vl-body > .tw')).backgroundImage, '和推文之间的分隔线是同一种线');
  t.eq(Math.round(r.left + rx), Math.round(av.left), '底线左端和推文头像的左边对齐');
  return t.done();
})()
