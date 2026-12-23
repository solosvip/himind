// 地址：#/X/作者
// 作者目录排得齐：窄窗口里右边的字母条不压在内容上（原来 900 宽时压住「最常收藏」的第 6 张，每行右边离它只有 2）；
// 筛选框那一条吸在顶上时是实心的白，下面不漏出滚过去的半行；悬停时每行的「置顶」按钮在同一条竖线上（原来随日期长短最多差 47）
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const R = el => el.getBoundingClientRect();
  const pins = () => [...new Set($$('.dir-row').slice(0, 40).map(r => Math.round(R(r.querySelector('.dir-pin')).left)))];
  await w(800);
  t.eq(pins().length, 1, '每行的「置顶」按钮在同一条竖线上', pins());
  t.eq(getComputedStyle($('.dir-filter')).backgroundImage, 'none', '吸在顶上的筛选那一条是实心的，不是往下渐隐透明');
  t.eq(getComputedStyle($('.dir-filter')).backgroundColor, getComputedStyle($('.dir-letter')).backgroundColor, '筛选那一条和字母标题一样白');
  const box = R($('.list-scroll'));
  t.ok(Math.abs((R($('.dir')).left - box.left) - (box.right - R($('.dir')).right)) < 1, '宽窗口：目录左右空得一样多');
  // 窄：缩小列表栏
  SH.win.style.width = '900px'; dispatchEvent(new Event('resize')); await w(900);
  const ix = R($('.dir-index')).left, right = Math.max(...$$('.dir-row .dir-meta, .dir-hero-row').map(e => R(e).right));
  t.ok(right <= ix - 6, '窄窗口：内容右边让出字母条的位置，不压在一起', [Math.round(right), Math.round(ix)]);
  SH.win.style.width = ''; dispatchEvent(new Event('resize')); await w(500);
  return t.done();
})()
