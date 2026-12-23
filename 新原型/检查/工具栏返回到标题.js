// 列表工具栏里返回按钮到标题隔 8，和详情工具栏里关闭按钮到作者一样（原来 16）；没有返回按钮时标题贴着内容的左线（和每条推文的头像对齐）
(async () => {
  const t = 检查工具(), { $, $$ } = t;
  await t.nav('X', 1000);
  const h = $('.tb-list .tb-h');
  t.eq(Math.round(h.getBoundingClientRect().left + parseFloat(getComputedStyle(h).paddingLeft)), Math.round($$('.list-scroll .tw .avatar')[1].getBoundingClientRect().left), '没有返回按钮时，列表标题贴着内容的左线（和每条推文的头像对齐）');
  await t.go('#/X/作者/' + encodeURIComponent(S.query('tweet', {})[0].author), 1200);
  const gap = tb => $(`${tb} .tb-h > :first-child`).getBoundingClientRect().left - $(`${tb} .tb-left > .cap`).getBoundingClientRect().right;
  t.eq([gap('.tb-list'), gap('.tb-detail')], [8, 8], '列表的返回按钮到标题、详情的关闭按钮到作者，都隔 8');
  return t.done();
})()
