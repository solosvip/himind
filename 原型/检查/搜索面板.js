// 搜索面板只是一个输入框：在哪里点放大镜就在哪里搜，条件做成框里的胶囊；回车以后结果显示在列表里（不在面板里），‹ 能一步步退回去
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const inp = () => $('.sx-panel input');
  const type = async v => { const i = inp(); i.value = v; i.dispatchEvent(new Event('input', { bubbles: true })); await w(300); };
  const key = (k, mods) => t.key(k, mods, 450, inp() || document);
  const chips = () => $$('.sx-panel .sx-chip').map(c => c.textContent);
  const adds = () => $$('.sx-add').map(b => b.textContent);
  const sugg = () => $$('.sx-panel .palette-row').map(r => r.querySelector('.palette-t').textContent);
  const magBtn = () => $('.tb-list .cap-btn[title$="⌘F"]');   // 放大镜：「在这一页里搜 ⌘F」，搜过以后是「改搜索条件 ⌘F」
  const mag = async () => { magBtn().click(); await w(450); };
  const back = () => ($('.tb-list [title^="返回"]') || {}).title || '';

  await t.go('#/X', 1000); await mag();
  t.ok(!!inp(), 'X 列表上点放大镜，弹出搜索面板');
  t.eq(chips(), ['X'], '面板里带着「X」胶囊：在 X 里搜');
  t.eq(adds(), ['分类', '作者', '收藏时间'], '能加的条件是分类、作者、收藏时间（来源已经定了）');
  await type('提示词');
  t.ok(sugg().includes('生图提示词'), '打「提示词」，建议里有名字对得上的分类', sugg());
  await key('Enter'); await w(700);
  t.ok(!inp(), '回车以后面板收起');
  t.ok(t.hash().startsWith('#/X/搜索/提示词'), '结果在 X 的列表里显示', t.hash());
  t.ok(t.title() === '搜索「提示词」' && +t.count() > 0, '工具栏写着搜的是什么、有几条', [t.title(), t.count()]);
  t.eq(t.opened(), SH.order[0], '搜索结果也打开第一条');
  t.eq(back(), '返回 全部推文 ⌘[', '工具栏左边的 ‹ 能退回全部推文');

  await mag(); $$('.sx-add').find(b => b.textContent === '作者').click(); await w(300);
  await type('gj');
  t.eq(sugg()[0], '工具箱阿木', '挑作者时打拼音首字母「gj」能筛出「工具箱阿木」');
  await key('Enter');
  t.ok(chips().includes('X') && chips().some(c => c.includes('工具箱阿木')), '选中的作者变成框里的胶囊', chips());
  await key('Enter'); await w(700);
  t.ok(t.hash().startsWith('#/X/搜索/提示词?作者=amu_tools'), '回车按「提示词 + 工具箱阿木」搜', t.hash());
  $('.tb-list [title^="返回"]').click(); await w(800);
  t.ok(t.hash().startsWith('#/X/搜索/提示词'), '点 ‹ 退回只搜「提示词」', t.hash());
  $('.tb-list [title^="返回"]').click(); await w(800);
  t.ok(/^#\/X(\?|$)/.test(t.hash()), '再点 ‹ 退回全部推文', t.hash());

  await t.key('f', { metaKey: true, shiftKey: true }, 450);
  t.ok(!!inp() && chips().length === 0, '⇧⌘F 打开搜全部的面板（没有来源胶囊）', chips());
  t.eq(adds(), ['来源', '分类', '作者', '收藏时间'], '搜全部时能加来源');
  await type('@阿木');
  t.ok(sugg().length > 0 && sugg().every(s => s.includes('阿木')), '@ 开头只给作者', sugg());
  await key('Escape');
  t.ok(!inp(), 'Esc 关掉面板');

  $('.sx-entry').click(); await w(450);
  await type('sgy');
  t.ok(sugg().includes('上个月'), '打「sgy」建议里有收藏时间「上个月」', sugg());
  await key('ArrowDown'); await key('Enter');
  t.eq(chips(), ['上个月'], '选了「上个月」，变成框里的胶囊');
  await key('Enter'); await w(800);
  t.ok(t.hash().startsWith('#/搜索?时间=上个月'), '只有时间也能搜：搜全部里上个月收藏的', t.hash());
  t.ok($$('.sx-gh').length > 1, '搜全部的结果按来源分组');

  await t.go('#/知识库', 1000); await mag();
  t.eq(chips(), ['知识库'], '知识库里点放大镜，在知识库里搜');
  t.eq(adds(), ['收藏时间'], '知识库只能加收藏时间（没有作者，分类不是收藏的那一套）');
  await type('提示词'); await key('Enter'); await w(800);
  t.ok(t.hash().startsWith('#/知识库/搜索/提示词'), '结果在知识库的列表里', t.hash());

  await t.go('#/X/作者', 900);
  t.ok(!magBtn(), '作者目录上没有放大镜');
  return t.done();
})()
