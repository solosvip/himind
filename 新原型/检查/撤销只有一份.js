// 撤销只有一份：提示条上的「撤销」和 ⌘Z 撤的是同一份记录——提示条撤过的 ⌘Z 不再撤第二遍，接着撤更早的那一步；
// 删分类、新建分类这类动作也进 ⌘Z；列表被删空以后撤销，列表重画、卡片回来
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const n = () => $$('.list-scroll [data-id]').length;
  const undoBtn = () => $$('.toast-act').filter(b => b.textContent === '撤销').pop();

  // 先标星、再移进废纸篓；提示条撤销废纸篓以后，⌘Z 撤的是标星
  await t.nav('X', 1000);
  const id = $('.list-scroll [data-id]').dataset.id, it = S.item(id), star0 = it.starred;
  S.toggleStar([id]); await w(200);
  $(`.list-scroll [data-id="${CSS.escape(id)}"]`).click(); await w(300);
  await t.key('Backspace', { metaKey: true }, 700);
  t.ok(it.trashed, '⌘⌫：这条进了废纸篓');
  undoBtn().click(); await w(600);
  t.ok(!it.trashed, '点提示条上的「撤销」：这条回来了');
  await t.key('z', { metaKey: true }, 600);
  t.ok(!it.trashed && it.starred === star0, '再按 ⌘Z：撤的是更早的标星，没有把刚撤回的那步再撤一遍', [it.trashed, it.starred]);

  // 从分类栏的菜单删分类：⌘Z 能撤，分类回到原位置，原来在里面的收藏回到里面
  const c = S.C.categories[1], at = 1, had = S.C.items.filter(i => i.cats.includes(c.id)).map(i => i.id);
  $(`.sb .scope-row[data-key="分类/${c.id}"] .scope-more`).click(); await w(300);
  $$('.menu .menu-item').find(b => b.textContent.includes('删除分类')).click(); await w(500);
  t.ok(!S.C.categories.includes(c), '菜单里删除分类：分类没了');
  await t.key('z', { metaKey: true }, 600);
  t.eq(S.C.categories.indexOf(c), at, '⌘Z：分类回到原来的位置');
  t.eq(S.C.items.filter(i => i.cats.includes(c.id)).length, had.length, '⌘Z：原来在这个分类里的收藏都回到里面');
  t.ok($(`.sb .scope-row[data-key="分类/${c.id}"]`), '⌘Z：分类栏里又看得到这个分类');

  // 新建分类也能 ⌘Z 撤掉
  const k0 = S.C.categories.length; S.addCat('临时分类'); await w(300);
  await t.key('z', { metaKey: true }, 500);
  t.eq(S.C.categories.length, k0, '新建分类以后 ⌘Z：新分类撤掉');

  // 卡片列表全删空，再撤销：卡片回来（原来空列表收到变化不重画）
  for (const ws of ['小红书', '抖音']) {
    await t.nav(ws, 1000);
    $('.list-scroll [data-id]').click(); await w(300);
    const n0 = n();
    await t.key('a', { metaKey: true }, 200); await t.key('Backspace', { metaKey: true }, 900);
    t.eq(n(), 0, `${ws}：全选删掉，列表空了`);
    await t.key('z', { metaKey: true }, 900);
    t.eq(n(), n0, `${ws}：⌘Z 以后卡片全回来，列表重画了`);
  }
  return t.done();
})()
