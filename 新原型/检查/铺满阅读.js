// 铺满窗口阅读：Esc 先退回分栏（和系统里退出全屏一样），再按一次才关详情；铺满时按 J 一路往下翻，退出来以后列表滚到翻到的那一条，不停在原来的地方
(async () => {
  const t = 检查工具(), { $, w } = t;
  for (const n of ['X', '小红书', '公众号']) {
    await t.nav(n, 1000);
    if (!SH.current()) { SH.open(SH.order[0]); await w(600); }
    await t.key('Enter', { metaKey: true, shiftKey: true }, 800);
    t.ok(SH.st.full, `${n}：⌘⇧↩ 铺满窗口`);
    for (let i = 0; i < 8; i++) await t.key('j', {}, 250);
    const cur = SH.current();
    t.eq(cur, SH.order[8], `${n}：铺满时按 8 次 J，翻到第 9 条`);
    await t.key('Escape', {}, 1500);   // 卡片先跟着列表变宽重排，排完再滚过去
    t.ok(!SH.st.full && SH.current() === cur, `${n}：按 Esc 先退回分栏，详情还开着`, [SH.st.full, SH.current()]);
    const r = SH.rowEl(cur), b = r && r.getBoundingClientRect(), sc = SH.listScroll.getBoundingClientRect();
    t.ok(b && b.top >= sc.top && b.bottom <= sc.bottom + 1, `${n}：退出来以后，列表滚到翻到的那一条（整条看得见）`, b ? [Math.round(b.top - sc.top), Math.round(b.bottom - sc.top), Math.round(sc.height)] : '这一行不在列表里');
  }
  await t.key('Enter', { metaKey: true, shiftKey: true }, 800);
  t.ok($('.cap-full').title.includes('Esc') || ($('.cap-full').getAttribute('aria-label') || '').includes('Esc'), '铺满时「恢复分栏」按钮的提示写 Esc', $('.cap-full').title || $('.cap-full').getAttribute('aria-label'));
  await t.key('Escape', {}, 800); await t.key('Escape', {}, 800);
  t.ok(!SH.isOpen(), '再按一次 Esc：详情关上');
  return t.done();
})()
