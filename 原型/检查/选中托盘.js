// 选中的样子：卡片和列表行下面垫一块白托盘（亮边 + 细描边 + 柔投影），不画彩色圈；第一排的托盘和投影不被切；点到详情里时托盘的投影收淡
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const css = (el, pseudo) => getComputedStyle(el, pseudo);

  for (const n of ['小红书', 'Instagram', '抖音', '哔哩哔哩', 'YouTube', '视频']) {
    await t.nav(n, 1100);
    const card = $('.list-scroll .xn.open, .list-scroll .vc.open'), plate = css(card, '::before');
    t.ok(plate.opacity === '1' && plate.backgroundColor === 'rgb(255, 255, 255)' && plate.boxShadow.includes('20px'), `${n}：打开的那张卡片下面垫着白托盘`, [plate.opacity, plate.backgroundColor]);
    const pic = card.querySelector('.xn-img, .vc-cover');
    t.ok(!/0, 122, 255/.test(css(pic).boxShadow), `${n}：图片外面没有蓝圈`, css(pic).boxShadow);
    // 托盘四边比卡片大 8、投影再往上漫约 14（0 6px 20px）：卡片和列表滚动区之间不能有哪一层外框把它切掉
    const plateTop = card.getBoundingClientRect().top + parseFloat(plate.top); let cut = null;
    for (let el = card.parentElement; el && el !== SH.listScroll; el = el.parentElement)
      if (css(el).overflowY !== 'visible' && plateTop - el.getBoundingClientRect().top < 14) cut = el.className;
    t.ok(!cut, `${n}：第一排托盘的投影没被外框切掉`, cut);
  }
  await t.nav('小红书', 1100);
  const card = $('.list-scroll .xn.open'), r = card.getBoundingClientRect(), plate = css(card, '::before');
  t.eq(Math.round(parseFloat(plate.borderTopLeftRadius)), Math.round(parseFloat(css(card.querySelector('.xn-img')).borderTopLeftRadius)) + 8, '托盘的圆角＝图片的圆角＋8，和卡片同心');
  t.eq(Math.round(parseFloat(plate.top)), -8, '托盘比卡片四边各大 8');
  $('.detail-pane').dispatchEvent(new MouseEvent('mousedown', { bubbles: true })); await w(400);
  t.ok(!css(card, '::before').boxShadow.includes('20px'), '点到详情里，选中的托盘投影收淡（焦点不在列表）', css(card, '::before').boxShadow);
  $('.list-pane').dispatchEvent(new MouseEvent('mousedown', { bubbles: true })); await w(400);
  t.ok(css(card, '::before').boxShadow.includes('20px'), '点回列表，托盘投影恢复');

  // 列表行：同一块白托盘
  for (const n of ['X', '公众号', '知识库']) {
    await t.nav(n, 1100);
    const row = $('.list-scroll [data-id].open'), p = css(row, '::before');
    t.ok(p.backgroundColor === 'rgb(255, 255, 255)' && p.boxShadow.includes('20px'), `${n}：选中的一行也是白托盘`, [p.backgroundColor, p.boxShadow.slice(0, 40)]);
  }
  return t.done();
})()
