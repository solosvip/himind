// 撤销说清楚撤的是哪条：提示条和 ⌘Z 都带上标题（「已把「…」移到废纸篓」「已撤销：标星「…」」），连删几条时叠着的提示条分得清；
// 撤回来的那条不在眼前的列表里，⌘Z 的提示条给「去看看」；进知识库也进撤销记录（原来不进，⌘Z 会跳过它去撤更早的一步）
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const msgs = () => $$('.toast:not([style*="opacity: 0"]) .toast-msg').map(m => m.textContent);
  const last = () => msgs().pop() || '';
  const head = id => { const it = S.item(id), s = (it.title || it.text.split('\n')[0]).trim(); return s.slice(0, 12); };
  const btn = label => $$('.toast-act').filter(b => b.textContent === label).pop();

  await t.nav('X', 1000);
  const a = SH.order[2]; SH.open(a, { replace: true }); await w(500);
  await t.key('s', {}, 300); await t.key('z', { metaKey: true }, 500);
  t.ok(last().startsWith('已撤销：') && last().includes(head(a)), '⌘Z 的提示条写着撤的是哪条', last());

  // 连删两条：两张提示条各写各的标题
  await t.nav('抖音', 1000);
  const [d1, d2] = [SH.order[0], SH.order[1]];
  SH.open(d1, { replace: true }); await w(400); await t.key('Backspace', { metaKey: true }, 700);
  SH.open(d2, { replace: true }); await w(400); await t.key('Backspace', { metaKey: true }, 700);
  const two = msgs().slice(-2);
  t.ok(two[0].includes(head(d1)) && two[1].includes(head(d2)), '连删两条：叠着的两张提示条各写各的标题，分得清哪个「撤销」是哪条', two);

  // 换到别的来源再 ⌘Z：撤回来的那条不在眼前，给「去看看」，点了去它那里
  await t.nav('X', 1000);
  await t.key('z', { metaKey: true }, 600);
  t.ok(!S.item(d2).trashed && btn('去看看'), '在 X 里 ⌘Z 撤的是抖音那条：提示条上有「去看看」');
  btn('去看看').click(); await w(1000);
  t.eq([t.hash().split('?')[0], SH.current()], ['#/抖音', d2], '点「去看看」：到抖音、打开撤回来的那条');

  // 进知识库能撤销
  await t.nav('X', 1000);
  const k = SH.order.find(id => !S.item(id).kb); SH.open(k, { replace: true }); await w(500);
  const n0 = S.K.entries.length;
  await t.key('l', {}, 1300);
  $$('.sheet-foot .btn.primary').pop().click(); await w(3000);
  $$('.sheet-foot .btn.primary').pop().click(); await w(800);
  const e = S.item(k).kb;
  t.ok(e && S.K.entries.length === n0 + 1, '走完入库：收藏标上入库，知识库多一条');
  t.ok(btn('撤销') && btn('去看看'), '入库的提示条带「撤销」和「去看看」', last());
  await t.key('z', { metaKey: true }, 700);
  t.ok(!S.item(k).kb && S.K.entries.length === n0 && !S.entry(e), '⌘Z 撤的就是刚才的入库：条目拿掉，收藏回到没入库', [S.item(k).kb, S.K.entries.length - n0]);
  t.ok(last().startsWith('已撤销：进知识库'), '⌘Z 的提示条写「已撤销：进知识库「…」」', last());
  // 在知识库里看着这个条目时撤销：不出错，详情不再是它
  await t.key('l', {}, 1300);
  $$('.sheet-foot .btn.primary').pop().click(); await w(3000);
  $$('.sheet-foot .btn.primary').pop().click(); await w(800);
  btn('去看看').click(); await w(1200);
  const e2 = S.item(k).kb;
  t.eq(SH.current(), e2, '点「去看看」：到知识库打开这个新条目');
  await t.key('z', { metaKey: true }, 900);
  t.ok(!S.entry(e2) && SH.current() !== e2, '看着新条目时 ⌘Z：条目拿掉，详情不再停在它上面', SH.current());
  return t.done();
})()
