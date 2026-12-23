// 从 ⌘K（或搜索、提示条的「去看看」）打开一条，列表跟着滚到它、它露在列表里（和邮件从搜索结果打开一样）；原来详情换了，列表停在原地，不知道它在哪
(async () => {
  const t = 检查工具(), { $, w } = t;
  // 露在列表里：工具栏盖在白块顶上，被它盖住的那一截不算看得见；whole 是整条都看得见
  const shown = (id, whole) => { const r = SH.rowEl(id), box = $('.list-scroll').getBoundingClientRect(), top = box.top + t.px('--toolbar-h', SH.win); if (!r) return false; const b = r.getBoundingClientRect(); return whole ? b.top >= top && b.bottom <= box.bottom : b.bottom > top + 20 && b.top < box.bottom - 20; };
  await t.nav('X', 1000);
  const far = SH.order[24];
  $('.list-scroll').scrollTop = 0; await w(400);
  t.ok(!shown(far), '列表在最上面，第 25 条看不见');
  await t.key('k', { metaKey: true }, 500);
  const inp = $('.palette-input'), it = S.item(far);
  inp.value = (it.title || it.text).slice(0, 10); inp.dispatchEvent(new Event('input', { bubbles: true })); await w(500);
  await t.key('Enter', {}, 1200, inp);
  t.eq(SH.current(), far, '⌘K 搜它的开头、回车：详情打开这条');
  t.ok(shown(far), '列表滚到这一条，它露在列表里');
  // 本来就看得见的，点了列表不动
  const near = SH.order.slice(20, 30).find(id => id !== far && shown(id, true)), top = $('.list-scroll').scrollTop;
  SH.rowEl(near).click(); await w(800);
  t.ok(Math.abs($('.list-scroll').scrollTop - top) < 2, '再点一条本来就看得见的：列表不跟着动', [top, $('.list-scroll').scrollTop]);
  return t.done();
})()
