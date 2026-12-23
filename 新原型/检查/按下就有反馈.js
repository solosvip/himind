// 按下就有反馈：列表行、卡片、侧栏行、作者目录行在按下的那一刻就是选中的灰（和访达一样），不等松手；
// 按的是行里的小按钮（标星、作者名）时这一行不变；右键不算；松手、拖走以后按下的样子收掉
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const sel = getComputedStyle(document.documentElement).getPropertyValue('--c-select').trim();
  const probe = document.createElement('div'); probe.style.background = sel; document.body.append(probe);
  const SEL = getComputedStyle(probe).backgroundColor; probe.remove();
  const down = (el, o = {}) => el.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, button: 0, ...o }));
  const up = () => document.dispatchEvent(new PointerEvent('pointerup', { bubbles: true }));
  const bg = (el, pe) => getComputedStyle(el, pe).backgroundColor;
  const cases = [
    ['公众号', () => $$('.list-scroll .ar')[2], '::before', '文章列表的行'],
    ['小红书', () => $$('.list-scroll .xn')[1], '::before', '小红书的卡片'],
    ['X', () => $$('.list-scroll .tw')[1], '::before', '推文列表的行'],
    ['X', () => $$('.sb-row').find(e => e.textContent.includes('公众号')), null, '侧栏的来源'],
    ['X', () => $$('.sb .scope-row')[2], null, '侧栏的分类'],
  ];
  for (const [ws, find, pe, name] of cases) {
    await t.nav(ws, 900);
    const el = find();
    down(el); await w(30);
    t.eq(bg(el, pe), SEL, `${name}：按下的那一刻就是选中的灰`);
    up(); await w(30);
    t.ok(!el.classList.contains('press'), `${name}：松手以后按下的样子收掉`);
  }
  await t.go('#/X/作者', 1000);
  const row = $$('.dir-row')[3]; down(row); await w(30);
  t.eq(bg(row), SEL, '作者目录的行：按下的那一刻就是选中的灰'); up();

  await t.nav('X', 900);
  const tw = $$('.list-scroll .tw')[2];
  down(tw.querySelector('button')); await w(30);
  t.ok(!tw.classList.contains('press'), '按的是行里的小按钮：这一行不变'); up();
  down(tw, { button: 2 }); await w(30);
  t.ok(!tw.classList.contains('press'), '右键按下：不算按下'); up();
  down(tw); tw.dispatchEvent(new Event('dragstart', { bubbles: true })); await w(30);
  t.ok(!tw.classList.contains('press'), '按下以后拖走：按下的样子收掉');
  return t.done();
})()
