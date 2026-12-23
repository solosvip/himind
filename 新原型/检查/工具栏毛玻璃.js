// 地址：#/公众号?d=w01
// 工具栏那一条是毛玻璃（照 Craft）：内容滚上去时从工具栏底下过，字糊成一团团、还透得出来；原来是上面四成整块白、再往下渐隐，字一滚到顶就被白盖没。
// 整条工具栏都是同一层半透明的底色（列表那条是白；详情直接写在纸上，那条垫同一张纸面）加模糊，最下面一小截淡出，不是一刀切
(async () => {
  const t = 检查工具(), { $, w } = t;
  const css = (el, k) => getComputedStyle(el)[k];
  // 颜色的不透明度：rgba(…, a) 或 color(srgb … / a)（color-mix 出来的是后一种），不写就是 1
  const alpha = c => { const m = c.match(/\/\s*([\d.]+)\s*\)$/) || c.match(/rgba\([^,]+,[^,]+,[^,]+,\s*([\d.]+)\)/); return m ? +m[1] : 1; };
  const BAND = t.px('--tb-band');
  for (const [sc, name] of [['.list-scroll', '列表'], ['.detail-scroll', '详情']]) {
    const s = $(sc); s.scrollTop = 200; s.dispatchEvent(new Event('scroll')); await w(400);
    const e = s.parentElement.querySelector(':scope > .edge'), r = e.getBoundingClientRect(), b = s.getBoundingClientRect();
    t.eq(+css(e, 'opacity'), 1, `${name}：滚下去以后工具栏后面那层玻璃出来了`);
    t.ok(Math.round(r.top) === Math.round(b.top) && r.height >= BAND, `${name}：玻璃从白块顶上一直盖到工具栏那一条下面（${BAND}）`, { top: [r.top, b.top], h: r.height });
    const u = getComputedStyle(e, '::before'), a = alpha(css(e, 'backgroundColor'));
    const own = css(e, 'backgroundImage') === 'none' && a > 0 && a < 1;   // 自己就是一层半透明的白
    const paper = css(e, 'backgroundImage') === 'none' && a === 0 && +u.opacity > 0 && +u.opacity < 1 && u.backgroundImage === getComputedStyle($('.stage')).backgroundImage;   // 底下垫一层半透明的纸面，和内容板同一份
    t.ok(own || paper, `${name}：整条是同一层半透明的底色（列表是白、详情是纸），没有一截整块的把字盖没`, [css(e, 'backgroundImage').slice(0, 60), css(e, 'backgroundColor'), u.opacity, u.backgroundImage.slice(0, 60)]);
    const blur = parseFloat((css(e, 'backdropFilter').match(/blur\(([\d.]+)px\)/) || [])[1]);
    t.ok(blur > 0 && blur <= 12, `${name}：底下滚过去的字是糊开的（毛玻璃），但糊得轻、还看得出一团团的字（糊到 20 以上字就整个化没了）`, css(e, 'backdropFilter'));
    t.ok(/linear-gradient/.test(css(e, 'maskImage') || css(e, 'webkitMaskImage')), `${name}：玻璃最下面一小截淡出，不是一刀切`, css(e, 'maskImage'));
  }
  return t.done();
})()
