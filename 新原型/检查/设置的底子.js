// 地址：#/设置/AI 模型
// 设置的底子：设置页直接放在玻璃内容板上，不再在玻璃和分组块之间垫一整块白板；分组块只比玻璃底稍深、没有阴影（照 Craft）。
// 这条守住三件事：所有设置分页都没有白板；离开设置后普通列表仍有白块；玻璃上的次要小字用专门且对比度够的颜色。
// 每页顶上不再有重复侧栏名字的页头卡；灰块里的按钮、下拉是白底（灰上不叠灰）；内容不再挤在 576 宽里、两边空着一大片；外观的纸样选中圈在灰块上不带白边
(async () => {
  const t = 检查工具(), { $, $$ } = t;
  const css = (el, k) => getComputedStyle(el)[k];
  const paint = v => { const d = SH.win.appendChild(document.createElement('i')); d.style.background = v; const c = css(d, 'backgroundColor'); d.remove(); return c; };
  const rgba = c => c.match(/[\d.]+/g).map(Number);
  const lum = c => { const [r, g, b] = c.slice(0, 3).map(v => { v /= 255; return v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; }); return .2126 * r + .7152 * g + .0722 * b; };
  const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m); return +((x + .05) / (y + .05)).toFixed(2); };
  const over = (front, back) => { const a = front[3] ?? 1; return [0, 1, 2].map(i => front[i] * a + back[i] * (1 - a)); };
  const WHITE = paint('var(--c-block)'), GROUP = paint('var(--c-group)'), GLASS_TEXT = paint('var(--c-text-2-glass)');
  for (const tab of ['AI 模型', '本地模型', '本地处理', '备份', '浏览器插件', '外观', '资料库']) {
    await t.go('#/设置/' + tab, 900);
    t.ok($('.list-scroll').classList.contains('on-glass') && css($('.list-scroll'), 'backgroundColor') === 'rgba(0, 0, 0, 0)' && css($('.list-scroll'), 'boxShadow') === 'none', `${tab}：直接放在玻璃内容板上，没有中间白板`, [$('.list-scroll').className, css($('.list-scroll'), 'backgroundColor'), css($('.list-scroll'), 'boxShadow')]);
    t.ok(!$('.set-hero'), `${tab}：顶上没有页头卡（页名已经写在工具栏里）`);
    const cards = $$('.settings .set-card');
    t.ok(cards.length && cards.every(c => css(c, 'backgroundColor') === GROUP && css(c, 'boxShadow') === 'none'), `${tab}：分组块是浅灰、没有阴影`, cards.map(c => css(c, 'backgroundColor') + ' ' + css(c, 'boxShadow')).slice(0, 2));
    const glassText = $$('.settings :is(.set-group-d, .set-desc, .set-mono, .set-val, .set-foot, .set-status, .set-time, .set-range-ends, .set-store-legend, .set-paper)').filter(x => !x.matches('.set-paper.on') && x.getBoundingClientRect().width && x.getBoundingClientRect().height);
    t.ok(glassText.length && glassText.every(x => css(x, 'color') === GLASS_TEXT), `${tab}：玻璃上的次要小字都用 c-text-2-glass`, glassText.filter(x => css(x, 'color') !== GLASS_TEXT).map(x => [x.className, css(x, 'color')]));
  }
  await t.go('#/设置/AI 模型', 900);
  const sel = $('.set-card .select');
  t.ok(sel && css(sel, 'backgroundColor') === WHITE && css(sel, 'boxShadow') !== 'none', '灰块里的下拉是白底带轻影', sel && css(sel, 'backgroundColor'));
  t.eq(Math.round($('.set-card').getBoundingClientRect().width), 800, '窗口 1440 宽时分组块 800 宽（原来 576，两边空着一大片）');
  await t.go('#/设置/外观', 900);
  const on = $('.set-paper.on i');
  t.ok(on && css(on, 'outlineColor') === paint('var(--c-accent)') && !css(on, 'boxShadow').includes(WHITE), '外观：选中的纸样外面一圈强调色，中间隔开的一圈是透明的（放在灰块上不多出一圈白边）', on && [css(on, 'outlineColor'), css(on, 'boxShadow')]);
  const search = $('.scope-search input');
  search.value = '图片'; search.dispatchEvent(new Event('input')); await t.w(200);
  t.eq($$('.scope-row').map(row => row.dataset.key), ['资料库'], '搜索设置「图片」：结果页只列资料库');
  t.ok($('.list-scroll').classList.contains('on-glass') && css($('.list-scroll'), 'backgroundColor') === 'rgba(0, 0, 0, 0)', '搜索设置有结果时：右边仍直接放在玻璃内容板上');
  search.value = '找不到的设置'; search.dispatchEvent(new Event('input')); await t.w(200);
  t.ok($('.set-scope-empty') && $('.list-scroll').classList.contains('on-glass') && css($('.list-scroll'), 'backgroundColor') === 'rgba(0, 0, 0, 0)', '搜索设置没有结果时：右边仍直接放在玻璃内容板上');
  await t.go('#/X', 900);
  t.ok(!$('.list-scroll').classList.contains('on-glass') && css($('.list-scroll'), 'backgroundColor') === WHITE, '离开设置：普通列表仍是一整块白，不被设置的玻璃样式带坏', [$('.list-scroll').className, css($('.list-scroll'), 'backgroundColor')]);
  const contrast = [false, true].map(inactive => {
    if (inactive) SH.win.dataset.inactive = ''; else delete SH.win.dataset.inactive;
    const glass = over(rgba(paint('var(--glass-content)')), rgba(paint('var(--glass-lum)')));
    return [ratio(rgba(GLASS_TEXT), glass), ratio(rgba(GLASS_TEXT), over(rgba(paint('var(--c-group)')), glass))];
  });
  delete SH.win.dataset.inactive;
  t.ok(contrast.flat().every(v => v >= 4.5), '玻璃和分组块上的次要小字在前台、后台都过 4.5:1', contrast);
  return t.done();
})()
