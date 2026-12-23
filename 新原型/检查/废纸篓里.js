// 废纸篓里：工具栏和每条上的按钮只有「放回」和「彻底删除」（原来还是标星、分类、进知识库，放回藏在「更多」里倒数第二项）；
// 多选也一样；最上面那行说明的右边有「清空…」，先确认，确认了这个来源的废纸篓就空了
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const acts = sel => $$(sel).map(b => b.dataset.act || b.title);
  await t.go('#/X/废纸篓', 1200);
  const n0 = SH.order.length, first = SH.current();
  t.ok(n0 > 3 && first, 'X 的废纸篓里有东西，开着第一条');
  t.eq(acts('.tb-detail .tb-right .cap-btn').filter(a => a !== '更多'), ['restore', 'purge'], '详情工具栏：只有「放回」「彻底删除」（加「更多」）');
  t.eq(acts(`.list-scroll [data-id="${CSS.escape(first)}"] .act`), ['restore', 'purge'], '列表里每条上的按钮：「放回」「彻底删除」');
  $('.tb-detail .cap-btn.restore').click(); await w(800);
  t.ok(!S.item(first).trashed && SH.current() !== first && SH.order.length === n0 - 1, '点「放回」：这条回去了，详情换成下一条');
  t.ok($$('.toast-msg').pop().textContent.includes('从废纸篓放回'), '提示条说放回了', $$('.toast-msg').pop().textContent);
  // 多选
  SH.rowEl(SH.order[0]).click(); await w(300);
  SH.rowEl(SH.order[1]).dispatchEvent(new MouseEvent('click', { bubbles: true, metaKey: true })); await w(400);
  t.eq($$('.tb-list .tb-right .cap-btn').map(b => b.title).filter(x => x !== '取消' && x), ['放回', '彻底删除… ⌘⌫'], '废纸篓里多选：工具栏是「放回」「彻底删除」');
  await t.key('Escape', {}, 300);
  // 清空
  $$('.trash-note button').find(b => b.textContent.startsWith('清空')).click(); await w(500);
  t.ok($('.dialog-wrap') && $('.dialog-wrap').textContent.includes('清空 X 的废纸篓'), '点「清空…」：先弹确认框，写着清空哪个来源的废纸篓');
  await t.key('Enter', {}, 1200, document.activeElement);
  t.ok(S.C.items.every(i => !(i.trashed && i.source === S.item(first).source)) && !!$('.list-scroll .empty'), '确认以后：X 的废纸篓空了，列表显示「废纸篓是空的」');
  return t.done();
})()
