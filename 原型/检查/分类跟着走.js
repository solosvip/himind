// 收藏的分类各来源共用：在一个来源里点了分类，换来源时分类不变；那个来源里这个分类是空的，就显示空页面和「哪些来源里有」的按钮
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const cat = S.C.categories.find(c => c.id === 'c-prompt');
  const btns = () => $$('.list-scroll .empty-acts .btn').map(b => b.textContent);
  const n = src => S.catCount(S.SRC[src], cat.id);

  await t.nav('X'); await t.scope('分类/' + cat.id);
  t.ok(t.hash().startsWith('#/X/分类/' + cat.id), 'X 里点「生图提示词」进了这个分类', t.hash());
  t.eq(t.count(), String(n('X')), '工具栏的条数是 X 里这个分类的条数');

  for (const src of ['公众号', '小红书', '视频', '网页']) {
    await t.nav(src, 1000);
    t.ok(t.hash().startsWith(`#/${src}/分类/${cat.id}`), `换到${src}，分类还是「${cat.name}」`, t.hash());
    t.eq(t.scopeOn(), '分类/' + cat.id, `${src}的侧栏里高亮的还是这个分类`);
    if (n(src)) t.ok(t.detail() === 'split' && t.count() === String(n(src)), `${src}里这个分类有 ${n(src)} 条：列出来并打开第一条`, [t.detail(), t.count()]);
    else {
      t.eq(t.emptyText(), `${src}里还没有「${cat.name}」`, `${src}里这个分类是空的：显示空页面，不跳走`);
      t.ok(btns().includes('X' + n('X')), '空页面上有「哪些来源里有」的按钮，带条数', btns());
    }
  }
  // 空页面上点「X132」：去 X 的这个分类
  const b = $$('.list-scroll .empty-acts .btn').find(x => x.textContent.startsWith('X'));
  b.click(); await w(1000);
  t.ok(t.hash().startsWith('#/X/分类/' + cat.id) && t.detail() === 'split', '空页面上点「X」按钮，到 X 的这个分类并打开第一条', [t.hash(), t.detail()]);

  await t.nav('X');
  t.ok(/^#\/X(\?|$)/.test(t.hash()) && t.title() === '全部推文', '再点一下正在看的来源，回到它的全部', [t.hash(), t.title()]);

  await t.scope('废纸篓'); await t.nav('公众号');
  t.eq(t.hash(), '#/公众号/废纸篓', '在废纸篓里换来源，还是看那个来源的废纸篓');
  await t.nav('公众号');
  t.ok(/^#\/公众号(\?|$)/.test(t.hash()), '再点公众号，回到全部文章', t.hash());

  await t.nav('X'); $('.sb .scope-row.author').click(); await w(900); await t.nav('公众号');
  t.ok(/^#\/公众号(\?|$)/.test(t.hash()), '作者页不跟着走：从 X 作者页点公众号，到公众号的全部', t.hash());

  await t.nav('X'); await t.scope('分类/' + cat.id);
  const k = String(SH.navOrder().indexOf('公众号') + 1);
  await t.key(k, { metaKey: true }, 900);
  t.ok(t.hash().startsWith('#/公众号/分类/' + cat.id), `在分类里按 ⌘${k} 换到公众号，分类也跟着`, t.hash());

  await t.nav('知识库'); await t.nav('公众号');
  t.ok(/^#\/公众号(\?|$)/.test(t.hash()), '从知识库回到公众号，是公众号的全部（知识库的分类和收藏的分类不是一套）', t.hash());
  return t.done();
})()
