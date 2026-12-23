// 删掉正开着的那条：详情换成它下面一条（最后一条就换上面一条），选中也跟过去，和邮件一样右边不一下子空掉；撤销时原来那条再打开。
// 废纸篓里按 ⌘⌫ 是彻底删除（先确认，和访达一样），不再弹「已移到废纸篓」的假提示；确认框回车按的是带焦点的那个按钮
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  for (const n of ['X', '小红书', '公众号']) {
    await t.nav(n, 1000);
    const o = SH.order.slice(); SH.open(o[1], { replace: true }); await w(500);
    await t.key('Backspace', { metaKey: true }, 800);
    t.eq(SH.current(), o[2], `${n}：删掉开着的第 2 条，详情换成原来的第 3 条`);
    t.eq([...S.sel.ids], [o[2]], `${n}：选中也跟到这一条上`);
    await t.key('z', { metaKey: true }, 800);
    t.eq(SH.current(), o[1], `${n}：⌘Z 以后，删掉的那条回来并重新打开`);
  }
  // 最后一条：换成上面一条
  await t.nav('公众号', 1000);
  const o = SH.order.slice(), last = o[o.length - 1];
  SH.open(last, { replace: true }); await w(500);
  await t.key('Backspace', { metaKey: true }, 800);
  t.eq(SH.current(), o[o.length - 2], '删掉最后一条：详情换成它上面一条');
  // 提示条上的撤销也一样重新打开
  $$('.toast-act').filter(b => b.textContent === '撤销').pop().click(); await w(800);
  t.eq(SH.current(), last, '点提示条上的「撤销」：删掉的那条重新打开');

  // 废纸篓里 ⌘⌫：彻底删除，先确认
  await t.go('#/X/废纸篓', 1000);
  const tr = SH.order.slice(); SH.open(tr[1], { replace: true }); await w(500);
  const toasts = $$('.toast').length;
  await t.key('Backspace', { metaKey: true }, 500);
  t.ok($('.dialog-wrap'), '废纸篓里按 ⌘⌫：弹出彻底删除的确认框');
  t.eq($$('.toast').length, toasts, '不弹「已移到废纸篓」的提示条（本来就在废纸篓里）');
  t.eq(document.activeElement.textContent, '彻底删除', '确认框一打开，焦点在「彻底删除」上（回车就删，和访达一样）');
  await t.key('Tab', {}, 100, document.activeElement); await t.key('Enter', {}, 500, document.activeElement);
  t.ok(S.item(tr[1]) && !$('.dialog-wrap:not(.out)'), 'Tab 到「取消」再回车：取消，这条还在');
  await t.key('Backspace', { metaKey: true }, 500); await t.key('Enter', {}, 900, document.activeElement);
  t.ok(!S.item(tr[1]), '再按 ⌘⌫、直接回车：彻底删掉了');
  t.eq(SH.current(), tr[2], '彻底删除以后，详情也换成下面一条');
  return t.done();
})()
