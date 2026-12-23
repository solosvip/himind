// 进列表默认打开第一条；切筛选等于换了个列表，从头看；离开再回来，还开着刚才那条；关掉了详情就一直关着；打开 0.7 秒算读过
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const seg = async label => { $$('.tb-list .seg button').find(b => b.textContent.trim() === label).click(); await w(1200); };

  // 每个来源、知识库都是进来就打开第一条
  for (const n of SH.navOrder()) {
    await t.go('#/' + n, 1100);
    t.ok(t.detail() === 'split' && t.opened() === SH.order[0], `进「${n}」打开第一条`, [t.detail(), t.opened(), SH.order[0]]);
  }
  await t.go('#/X', 1100);

  t.ok(t.detail() === 'split' && t.opened() === SH.order[0], '一进 X 就打开第一条', [t.detail(), t.opened(), SH.order[0]]);
  await w(800);
  t.ok(S.item(t.opened()).read, '打开 0.7 秒以后算读过（自动打开的也算）');

  SH.listScroll.scrollTop = 3000; await w(300);
  await seg('星标');
  t.ok(t.opened() === SH.order[0] && S.item(t.opened()).starred, '切到「星标」：打开星标列表的第一条', t.opened());
  t.eq(Math.round(SH.listScroll.scrollTop), 0, '切筛选后列表从头看');
  await seg('全部');
  t.eq(t.opened(), SH.order[0], '切回「全部」：打开全部的第一条');

  const third = SH.order[2]; SH.open(third); await w(900);
  await t.nav('公众号'); await t.nav('X');
  t.eq(t.opened(), third, '点开第三条，去公众号再回来，还开着第三条');

  SH.close(); await w(800); await t.nav('公众号'); await t.nav('X');
  t.eq(t.detail(), 'none', '关掉详情以后，离开再回来还是关着');
  await seg('未读');
  t.eq(t.detail(), 'none', '关着详情时切「未读」，详情保持关着');
  await seg('全部');

  // 停不到 0.7 秒就换走的不算读过
  const [unread, other] = SH.order.filter(id => !S.item(id).read && id !== t.opened());
  SH.open(unread); await w(300); SH.open(other); await w(900);
  t.ok(!S.item(unread).read, '只停了 0.3 秒就换走的那条，还是未读');
  return t.done();
})()
