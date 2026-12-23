// 地址：#/设置/AI 模型
// 设置页纵向宁松勿紧：分组块里第一行、最后一行的东西离块的上下边至少 16（原来块没有上下内边距，「添加模型…」的加号离块底边只有 6，太挤）；
// 一行 44、带说明的 60；组与组隔 32，组标题到块 12
(async () => {
  const t = 检查工具(), { $, $$ } = t;
  const box = el => el.getBoundingClientRect();
  const span = el => { const r = [...el.querySelectorAll('*')].map(box).filter(b => b.width && b.height); return { top: Math.min(...r.map(b => b.top)), bottom: Math.max(...r.map(b => b.bottom)) }; };
  for (const tab of ['AI 模型', '本地模型', '本地处理', '资料库', '浏览器插件', '备份', '外观']) {
    await t.go('#/设置/' + tab, 900);
    const tight = $$('.settings .set-card').map(c => {
      const kids = [...c.children].filter(k => box(k).height), cb = box(c);
      const top = span(kids[0]).top - cb.top, bottom = cb.bottom - span(kids[kids.length - 1]).bottom;
      return top < 16 - .5 || bottom < 16 - .5 ? `${(kids[0].textContent || '').slice(0, 8)}…：上 ${Math.round(top)}、下 ${Math.round(bottom)}` : null;
    }).filter(Boolean);
    t.eq(tight, [], `${tab}：每个分组块里第一行、最后一行离块边至少 16`);
    const g = $$('.settings > .set-group'), gaps = g.slice(1).map((x, i) => Math.round(box(x).top - box(g[i]).bottom));
    t.ok(gaps.every(x => x === 32), `${tab}：组与组隔 32`, gaps);
    const hc = $$('.settings .set-group-h').map(hd => Math.round(box(hd.nextElementSibling).top - box(hd.querySelector('.grow')).bottom));
    t.ok(hc.every(x => x === 12), `${tab}：组标题（说明）到分组块 12`, hc);
  }
  await t.go('#/设置/AI 模型', 900);
  t.eq([Math.round(box($$('.set-group')[1].querySelector('.set-row')).height), Math.round(box($('.set-add')).height)], [60, 44], '带说明的一行 60、单行 44');
  return t.done();
})()
