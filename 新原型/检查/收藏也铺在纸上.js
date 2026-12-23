// 地址：#/X
// 收藏和知识库共用一张纸（设置「外观」里换，全应用一种）：每个来源的内容板上铺着纸，列表是纸上的一块白，详情不垫白块、字直接写在纸上，
// 详情里吸顶的条（推文的回复栏、视频的播放区）、工具栏毛玻璃底下那层都是和内容板一模一样的纸面；原来收藏的内容板是玻璃、详情是一块白，只有知识库是纸。设置页不铺纸，照旧是玻璃内容板（照 Craft）
(async () => {
  const t = 检查工具(), { $, w } = t;
  const css = (el, k, p) => getComputedStyle(el, p)[k], bg = (el, p) => css(el, 'backgroundImage', p);
  const paint = v => { const d = SH.win.appendChild(document.createElement('i')); d.style.background = v; const c = css(d, 'backgroundColor'); d.remove(); return c; };
  // 颜色拆成 [r, g, b, 不透明度]：rgb()、rgba() 或 color(srgb …)（color-mix 出来的是后一种）
  const rgba = c => { let m = c.match(/color\(srgb ([\d.]+) ([\d.]+) ([\d.]+)(?: \/ ([\d.]+))?\)/); if (m) return [m[1] * 255, m[2] * 255, m[3] * 255, m[4] ?? 1].map(Number); m = c.match(/rgba?\(([\d.]+), ([\d.]+), ([\d.]+)(?:, ([\d.]+))?\)/); return [m[1], m[2], m[3], m[4] ?? 1].map(Number); };
  const top = el => rgba(bg(el).match(/color\(srgb[^)]*\)|rgba?\([^)]*\)/)[0]);   // 最上面那层（纸）的第一个颜色
  const isPaper = (el, token, a = 1) => { const want = [...rgba(paint(`var(${token})`)).slice(0, 3), a]; return top(el).every((v, i) => Math.abs(v - want[i]) < (i === 3 ? .02 : 1.5)); };
  const sameBoard = el => bg(el) === bg($('.stage')) && css(el, 'backgroundAttachment').startsWith('fixed');   // 和内容板同一份纸面，钉在窗口上
  const WHITE = paint('var(--c-block)'), CLEAR = 'rgba(0, 0, 0, 0)';
  const open = async (src, ms = 1200) => { await t.nav(src, 900); SH.open(SH.order[0], { replace: true }); await w(ms); };
  for (const src of ['X', '公众号', '小红书', 'YouTube', '文件', '知识库']) {
    await open(src);
    const d = $('.detail-scroll'), edge = $('.detail-inner > .edge');
    t.ok(isPaper($('.stage'), '--paper-mi'), `${src}：内容板上铺着纸（默认米灰、不透）`, top($('.stage')));
    t.eq(css($('.list-scroll'), 'backgroundColor'), WHITE, `${src}：列表是纸上的一块白`);
    t.ok(css(d, 'backgroundColor') === CLEAR && bg(d) === 'none' && css(d, 'boxShadow') === 'none', `${src}：详情不垫白块、没有影子，字直接写在纸上`, [css(d, 'backgroundColor'), css(d, 'boxShadow')]);
    t.ok(bg(edge) === 'none' && bg(edge, '::before') === bg($('.stage')) && Math.abs(css(edge, 'opacity', '::before') - t.px('--bar-mix') / 100) < .01, `${src}：详情工具栏那一条的毛玻璃底下垫的是同一张纸面（留六成），不是白`, [bg(edge).slice(0, 40), bg(edge, '::before').slice(0, 60), css(edge, 'opacity', '::before')]);
  }
  await open('X');
  t.ok(sameBoard($('.detail-box .replies-bar')), '推文详情：吸顶的回复栏垫的是和内容板一模一样的纸面，不是一条白', bg($('.detail-box .replies-bar')).slice(0, 60));
  await open('YouTube');
  t.ok(sameBoard($('.detail-box .vd-stage')), '视频详情：停在顶上的播放区两边露出同一张纸，不是白', bg($('.detail-box .vd-stage')).slice(0, 60));

  // 换纸：收藏也跟着换
  await t.go('#/设置/外观', 900);
  const papers = () => [...document.querySelectorAll('.set-paper')];
  t.ok($('.set-group-t') && $('.set-group-t').textContent === '纸' && /收藏/.test($('.set-group-d').textContent), '设置「外观」：组名叫「纸」，说明写着收藏和知识库都用它', [$('.set-group-t') && $('.set-group-t').textContent, $('.set-group-d') && $('.set-group-d').textContent]);
  t.eq(top($('.stage'))[3], 0, '设置页不铺纸，照旧是玻璃内容板');
  papers().find(b => b.textContent === '白').click(); await w(300);
  await open('公众号');
  t.ok(isPaper($('.stage'), '--paper-white'), '外观里选「白」：公众号的内容板跟着换成白纸', top($('.stage')));
  PAPER.choose('淡蓝'); await w(300);
  t.ok(isPaper($('.stage'), '--paper-blue-top') && /72%/.test(bg($('.stage'))), '选「淡蓝」：收藏的内容板也是顶上淡蓝、往下透出桌面', bg($('.stage')).slice(0, 120));
  PAPER.choose('米灰');
  return t.done();
})()
