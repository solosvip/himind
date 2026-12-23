// 选中的样子：卡片和列表行下面垫同一种灰块（--c-select），不画彩色圈、不铺彩色底；卡片的灰块比卡片四边各大 --card-plate、圆角和图片同心，第一排的灰块不被切；
// 点到详情里（焦点不在列表）时灰块退成浅一档（--c-select-quiet），点回列表恢复
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const css = (el, pseudo) => getComputedStyle(el, pseudo);
  const paint = v => { const i = document.createElement('i'); i.style.background = v; document.body.append(i); const c = getComputedStyle(i).backgroundColor; i.remove(); return c; };
  const SEL = paint('var(--c-select)'), QUIET = paint('var(--c-select-quiet)'), PLATE = t.px('--card-plate'), ACCENT = paint('var(--c-accent)').match(/\d+, \d+, \d+/)[0];

  for (const n of ['小红书', 'Instagram', '抖音', '哔哩哔哩', 'YouTube', '视频']) {
    await t.nav(n, 1100);
    const card = $('.list-scroll .xn.open, .list-scroll .vc.open'), plate = css(card, '::before');
    t.ok(plate.opacity === '1' && plate.backgroundColor === SEL, `${n}：打开的那张卡片下面垫着选中的灰块`, [plate.opacity, plate.backgroundColor]);
    const pic = card.querySelector('.xn-img, .vc-cover');
    t.ok(!css(pic).boxShadow.includes(ACCENT), `${n}：图片外面没有强调色的圈`, css(pic).boxShadow);
    // 灰块四边比卡片大 --card-plate：卡片和列表滚动区之间不能有哪一层外框把它切掉
    const plateTop = card.getBoundingClientRect().top + parseFloat(plate.top); let cut = null;
    for (let el = card.parentElement; el && el !== SH.listScroll; el = el.parentElement)
      if (css(el).overflowY !== 'visible' && plateTop < el.getBoundingClientRect().top) cut = el.className;
    t.ok(!cut, `${n}：第一排的灰块没被外框切掉`, cut);
  }
  await t.nav('小红书', 1100);
  const card = $('.list-scroll .xn.open'), plate = css(card, '::before');
  t.eq(Math.round(parseFloat(plate.borderTopLeftRadius)), Math.round(parseFloat(css(card.querySelector('.xn-img')).borderTopLeftRadius)) + PLATE, `灰块的圆角＝图片的圆角＋${PLATE}，和卡片同心`);
  t.eq(Math.round(parseFloat(plate.top)), -PLATE, `灰块比卡片四边各大 ${PLATE}`);
  $('.detail-pane').dispatchEvent(new MouseEvent('mousedown', { bubbles: true })); await w(400);
  t.eq(css(card, '::before').backgroundColor, QUIET, '点到详情里，选中的灰块退成浅一档（焦点不在列表）');
  $('.list-pane').dispatchEvent(new MouseEvent('mousedown', { bubbles: true })); await w(400);
  t.eq(css(card, '::before').backgroundColor, SEL, '点回列表，灰块恢复');

  // 列表行：同一种灰块，没有投影
  for (const n of ['X', '公众号', '知识库']) {
    await t.nav(n, 1100);
    const row = $('.list-scroll [data-id].open'), p = css(row, '::before');
    t.ok(p.backgroundColor === SEL && p.boxShadow === 'none', `${n}：选中的一行也是同一种灰块，没有投影`, [p.backgroundColor, p.boxShadow.slice(0, 40)]);
  }
  return t.done();
})()
