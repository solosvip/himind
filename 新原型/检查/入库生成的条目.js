// 入库生成的知识库条目：推文这种没有标题的，标题不是半句话（结尾不留冒号逗号，不带「发现一个宝藏」「结论先放这」这类引子）；
// 摘要不拿正文第一句凑（原来标题、摘要、正文第一段是同一句话连着出现三遍）；刚入库的在知识库列表最上面（原来排在同一天的旧条目下面）
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const walk = async id => { SH.open(id, { replace: true }); await w(400); await t.key('l', {}, 1300); await t.key('Enter', {}, 3000); await t.key('Enter', {}, 800); return S.entry(S.item(id).kb); };
  await t.nav('X', 1000);
  const pick = re => S.C.items.find(it => it.source === S.item(SH.order[0]).source && !it.title && !it.kb && re.test(it.text.split('\n')[0]));
  const a = pick(/^新模型的长记忆/), b = pick(/^发现一个宝藏/);
  t.ok(a && b, '找到两条开头是「…结论先放这：」「发现一个宝藏：…」的推文');
  const ea = await walk(a.id), eb = await walk(b.id);
  t.eq(ea.title, '新模型的长记忆功能实测了一晚上', '「…实测了一晚上，结论先放这：」→ 标题去掉后面的引子和冒号');
  t.eq(eb.title, '会议录音直接拖进去，3 分钟出纪要和待办清单', '「发现一个宝藏：会议录音…」→ 标题去掉前面的引子，取到逗号处');
  const firstPara = e => e.sections[0].paras[0][1];
  t.ok(ea.abstract !== firstPara(ea) && eb.abstract !== firstPara(eb), '摘要和正文第一段不是同一句话');
  await t.nav('知识库', 1200);
  const rows = $$('.list-scroll [data-id]').map(r => r.dataset.id);
  t.eq(rows.slice(0, 2), [eb.id, ea.id], '知识库列表：刚入库的两条在最上面，后入的在前', rows.slice(0, 4));
  return t.done();
})()
