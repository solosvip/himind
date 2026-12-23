// 多选和访达一样：⌘ 点一条加一条、再点去掉；⇧ 点是从上一次点的那条连到这一条，⌘ 点过的不丢；再 ⇧ 点别处，连的那一段跟着换。
// 退出多选（Esc、「取消」、⌘ 点到只剩一条）：列表上开着的、详情、地址说的始终是同一条——原来全选后按 Esc，详情跳到列表第一条（早滚出视野了），地址和列表还停在原来那条，按 S 标到了看不见的那条
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const click = (id, mods = {}) => SH.rowEl(id).dispatchEvent(new MouseEvent('click', { bubbles: true, ...mods }));
  const ids = () => SH.order.filter(id => S.sel.ids.has(id)).map(id => SH.order.indexOf(id));
  await t.nav('公众号', 1000);
  click(SH.order[0]); await w(400);
  click(SH.order[4], { metaKey: true }); await w(200);
  t.eq(ids(), [0, 4], '点第 1 条、⌘ 点第 5 条：选着这两条');
  click(SH.order[7], { shiftKey: true }); await w(200);
  t.eq(ids(), [0, 4, 5, 6, 7], '再 ⇧ 点第 8 条：从第 5 条连到第 8 条，第 1 条（⌘ 点过的）还选着');
  click(SH.order[5], { shiftKey: true }); await w(200);
  t.eq(ids(), [0, 4, 5], '再 ⇧ 点第 6 条：连的那一段缩成第 5–6 条，第 1 条还在');
  click(SH.order[2], { metaKey: true }); await w(200);
  click(SH.order[3], { shiftKey: true }); await w(200);
  t.eq(ids(), [0, 2, 3, 4, 5], '⌘ 点第 3 条再 ⇧ 点第 4 条：前面选着的都在，加上第 3–4 条');
  click(SH.order[1]); await w(400);
  click(SH.order[3], { shiftKey: true }); await w(200);
  t.eq(ids(), [1, 2, 3], '直接点一条（不按键）就从头选：再 ⇧ 点只连这一段');

  // 三处说的是不是同一条：选中的、列表上标着开着的、详情里的、地址里的
  const same = () => { const o = $('.list-scroll [data-id].open'); return [S.selected().join(), o && o.dataset.id, SH.current(), HM.route().d]; };
  await t.nav('X', 1000);
  t.ok(!!$('.list-scroll .tw') && !$('.list-scroll .ar') && S.sel.ids.size <= 1, '多选着点侧栏换到 X：列表换成推文，选中清掉（原来换页时报错，列表停在公众号）');
  const four = SH.order[3];
  click(four); await w(500);
  await t.key('a', { metaKey: true }, 500);
  t.ok(S.sel.ids.size === SH.order.length && !!$('.detail-box .stack, .detail-box [class*="stack"]'), '⌘A 全选：详情里是叠起来的卡片');
  await t.key('Escape', {}, 700);
  t.eq(same(), [four, four, four, four], '全选后按 Esc：回到全选前在看的那条，选中、列表、详情、地址都是它');
  await t.key('a', { metaKey: true }, 500);
  $$('.tb-list .cap-btn.txt').find(b => b.textContent === '取消').click(); await w(700);
  t.eq(same(), [four, four, four, four], '全选后点工具栏的「取消」：和 Esc 一样回到这一条');
  // ⌘ 点到只剩一条：留下的是哪条，就打开哪条
  const [a, b] = [SH.order[1], SH.order[2]];
  click(a); await w(400); click(b, { metaKey: true }); await w(300); click(a, { metaKey: true }); await w(700);
  t.eq(same(), [b, b, b, b], '⌘ 点去掉一条、只剩一条：打开留下的那条，选中、列表、详情、地址一致');
  return t.done();
})()
