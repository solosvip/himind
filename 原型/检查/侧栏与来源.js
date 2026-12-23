// 侧栏的来源、顺序、每个来源的列表和作者那一节、⌘ 数字键的顺序、搜全部时结果按来源分组
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const 顺序 = ['知识库', 'X', 'Reddit', 'Instagram', 'YouTube', '公众号', '小红书', '抖音', '哔哩哔哩', '视频', '网页', '文件'];   // 英文名的平台在上，中文名的在下，最后是不按平台分的三个
  t.eq(t.sidebar(), 顺序, '侧栏按定好的顺序列出知识库和收过东西的来源');
  t.eq(SH.navOrder(), 顺序, '⌘1–9 按侧栏从上到下的顺序切');

  const secs = () => $$('.sb .scope-sec').map(x => x.textContent.replace(/\d+$/, '').trim());
  for (const s of S.SOURCES) {
    await t.nav(s.n, 1000);
    t.ok(t.hash().startsWith(`#/${s.n}`), `点侧栏「${s.n}」到了它自己的列表`, t.hash());
    t.eq(t.title(), '全部' + s.word, `「${s.n}」列表的标题叫「全部${s.word}」`);
    t.ok(t.detail() === 'split' && t.opened() === SH.order[0], `进「${s.n}」自动打开第一条`, [t.detail(), t.opened(), SH.order[0]]);
    const authorSec = secs().find(x => /作者|网站/.test(x));
    if (s.authorTitle) t.eq(authorSec, s.authorTitle, `「${s.n}」侧栏里作者那一节写明是哪个来源的`);
    else t.ok(!authorSec, `「${s.n}」是自己拖进来的，没有作者那一节`, authorSec);
  }
  await t.nav('抖音');
  const cover = $('.list-scroll .vc-cover').getBoundingClientRect();
  t.ok(cover.height > cover.width, '抖音的封面是竖的', [Math.round(cover.width), Math.round(cover.height)]);
  await t.nav('哔哩哔哩');
  const cover2 = $('.list-scroll .vc-cover').getBoundingClientRect();
  t.ok(cover2.width > cover2.height, '哔哩哔哩的封面是横的', [Math.round(cover2.width), Math.round(cover2.height)]);

  // 作者页：作者卡写着这个人收了几条、去主页的按钮按平台叫
  await t.nav('抖音'); $('.sb .scope-row.author').click(); await w(1000);
  t.ok(/^#\/抖音\/作者\//.test(t.hash()), '点侧栏的作者进了作者页', t.hash());
  t.ok(($('.card-author') || {}).textContent.includes('打开抖音主页'), '作者卡上的按钮写「打开抖音主页」', ($('.card-author') || {}).textContent);

  // 搜全部：结果按来源分组，各来源按侧栏的顺序，知识库一组在最后（从哪个来源搜进来的，那一组排第一；这里从侧栏第一个来源搜）
  await t.nav(顺序[1]);
  HM.search.go({ src: null, q: '一人', cat: null, author: null, time: null }); await w(1200);
  const groups = $$('.sx-gh').map(g => g.textContent.replace(/\d.*$/, ''));
  t.ok(groups.length > 1, '搜全部时结果按来源分了组', groups);
  t.eq(groups, [...顺序.slice(1), '知识库'].filter(n => groups.includes(n)), '结果分组按侧栏的来源顺序，知识库在最后');
  return t.done();
})()
