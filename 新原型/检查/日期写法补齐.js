// 日期写法补齐：知识库条目的「认知时间线」、入库预览里的日期也写「10月18日」（原来是「2026-10-18」）；文件详情标题就是文件名时不再把文件名写第二遍；
// 文件列表和详情那一行的「·」两边一样宽
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  await t.nav('知识库', 1200);
  SH.open(S.K.entries[0].id, { replace: true }); await w(800);
  const days = $$('.detail-box #sec-认知时间线 td:first-child').map(td => td.textContent);
  t.ok(days.length && days.every(d => /^(\d{4}年)?\d{1,2}月\d{1,2}日$/.test(d)), '认知时间线的日期写「10月18日」', days);
  await t.nav('文件', 1000);
  const it = S.item(SH.current()), parts = $$('.detail-box .fl-facts .meta-part').map(p => p.textContent);
  t.ok(parts.length > 1 && !parts.includes(it.file), '文件详情：标题就是文件名，下面那行不再写一遍', parts);
  t.ok(parts.some(p => p.startsWith('添加于 ') && /月/.test(p)), '文件详情：写「添加于 10月18日」');
  const uneven = $$('.meta-dot').map(d => { const r = d.getBoundingClientRect(), a = d.previousElementSibling.getBoundingClientRect(), b = d.nextElementSibling.getBoundingClientRect(); return Math.abs((r.left - a.right) - (b.left - r.right)); }).filter(x => x > .5);
  t.eq(uneven, [], '文件列表和详情：「·」两边一样宽');
  return t.done();
})()
