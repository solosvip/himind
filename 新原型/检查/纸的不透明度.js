// 地址：#/设置/外观
// 外观里的纸：米灰、白、淡蓝、侧栏色，最后是「透明」（不铺纸，就是玻璃内容板，和设置页一样）。单色的纸拉满是整张不透的纸；侧栏色就是侧栏看上去的那个灰（原来做成了侧栏那层玻璃，拉满也透、透出桌面上下不一样的颜色）。
// 选了纸可以拖不透明度（30%～100%）：
// 每种纸各记各的，第一次用是默认值，调过就记住，换别的纸再换回来还是调过的值；选「透明」时这一组用不上、变灰。
// 纸透了以后，吸顶的条、盖在列表上的详情还是和内容板同一份纸面（不出一条色带）；详情里的次要小字在每种纸上、最透的时候、窗口在后台时都过 4.5:1
(async () => {
  const t = 检查工具(), { $, $$, w } = t;
  const css = (el, k) => getComputedStyle(el)[k], bg = el => css(el, 'backgroundImage');
  const paint = (v, k = 'backgroundColor', at = SH.win) => { const d = at.appendChild(document.createElement('i')); d.style[k === 'color' ? 'color' : 'background'] = v; const c = css(d, k); d.remove(); return c; };
  // 颜色拆成 [r, g, b, 不透明度]：rgb()、rgba() 或 color(srgb …)（color-mix 出来的是后一种）
  const rgba = c => { let m = c.match(/color\(srgb ([\d.]+) ([\d.]+) ([\d.]+)(?: \/ ([\d.]+))?\)/); if (m) return [m[1] * 255, m[2] * 255, m[3] * 255, m[4] ?? 1].map(Number); m = c.match(/rgba?\(([\d.]+), ([\d.]+), ([\d.]+)(?:, ([\d.]+))?\)/); return [m[1], m[2], m[3], m[4] ?? 1].map(Number); };
  const colors = el => bg(el).match(/color\(srgb[^)]*\)|rgba?\([^)]*\)/g).map(rgba);   // 纸面从上往下每一层里的颜色：先是纸（两个），再是那层玻璃
  const near = (a, b) => a.every((v, i) => Math.abs(v - b[i]) < (i === 3 ? .02 : 1.5));
  const isPaper = (el, token, a) => near(colors(el)[0], [...rgba(paint(`var(${token})`)).slice(0, 3), a]);
  const lum = c => { const [r, g, b] = c.slice(0, 3).map(v => { v /= 255; return v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; }); return .2126 * r + .7152 * g + .0722 * b; };
  const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m); return +((x + .05) / (y + .05)).toFixed(2); };
  const over = (f, b) => [0, 1, 2].map(i => f[i] * f[3] + b[i] * (1 - f[3])).concat(1);   // 半透明的颜色盖在另一个颜色上
  const tok = v => rgba(paint(`var(${v})`));
  const inactive = on => { if (on) SH.win.dataset.inactive = ''; else delete SH.win.dataset.inactive; };   // 窗口在后台

  const papers = () => $$('.set-paper'), pick = async n => { papers().find(b => b.textContent === n).click(); await w(300); };
  const range = () => $('.set-range'), drag = async v => { range().value = v; range().dispatchEvent(new Event('input')); await w(200); };
  const alphaGroup = () => range().closest('.set-group'), shown = () => alphaGroup().querySelector('.q-num').textContent;
  const GLASS = bg($('.stage'));   // 设置页的内容板：不铺纸的玻璃
  try {
    t.eq(papers().map(b => b.textContent), ['米灰', '白', '淡蓝', '侧栏色', '透明'], '外观里有米灰、白、淡蓝、侧栏色几种纸，最后是「透明」');
    t.eq(shown(), '100%', '米灰第一次用：不透明度是默认的 100%');
    t.eq(+range().min, 30, '最透只能拉到 30%（再透就选「透明」）');
    await drag(40);
    t.eq(shown(), '40%', '拖到 40%：右边跟着写 40%');
    t.ok(isPaper($('.set-paper-demo'), '--paper-mi', .4) && isPaper($('.set-paper.on i'), '--paper-mi', .4), '上面的样张和米灰那块纸样跟着变透', colors($('.set-paper-demo'))[0]);
    await pick('白');
    t.eq(shown(), '100%', '换成白：白没调过，还是默认的 100%，不跟着米灰的 40%');
    await pick('米灰');
    t.eq(shown(), '40%', '换回米灰：还是刚才调的 40%，每种纸各记各的');

    await t.nav('公众号', 900); SH.open(SH.order[0], { replace: true }); await w(1000);
    t.ok(isPaper($('.stage'), '--paper-mi', .4), '公众号的内容板：米灰的纸变成 40%，透出底下的玻璃', colors($('.stage'))[0]);
    const was = SH.win.dataset.detail; SH.win.dataset.detail = 'overlay'; await w(50);
    t.ok(bg($('.detail-scroll')) === bg($('.stage')), '窗口窄到一次只显示一栏、详情盖在列表上时：详情垫的还是同一份纸面，纸透了也透不出底下的列表', bg($('.detail-scroll')).slice(0, 80));
    SH.win.dataset.detail = was; SH.relayout(); await w(300);
    await t.nav('X', 900); SH.open(SH.order[0], { replace: true }); await w(1000);
    const bar = $('.detail-box .replies-bar');
    t.ok(bg(bar) === bg($('.stage')) && css(bar, 'backgroundAttachment').startsWith('fixed'), '纸调透了：推文吸顶的回复栏还是和内容板同一份纸面、钉在窗口上，看不出一条色带', bg(bar).slice(0, 80));

    await t.go('#/设置/外观', 900); await pick('透明');
    t.ok(alphaGroup().classList.contains('off') && alphaGroup().inert && shown() === '—', '选「透明」：不透明度那一组用不上，整组变灰、点不了', [alphaGroup().className, shown()]);
    await t.nav('公众号', 900);
    t.ok(colors($('.stage'))[0][3] === 0 && bg($('.stage')) === GLASS, '选「透明」：不铺纸，收藏的内容板就是玻璃内容板，和设置页一模一样', bg($('.stage')).slice(0, 80));

    const solid = PAPER.list.filter(p => p.种 === '单色');
    t.ok(solid.length && solid.every(p => (p.默认 ?? PAPER.MAX) === PAPER.MAX && p.色.length === 1 && tok(p.色[0])[3] === 1), '单色的纸（米灰、白、侧栏色）第一次用是 100%，颜色本身不透：拉满是整张不透的纸', solid.map(p => [p.名, tok(p.色[0])]));
    // 侧栏看上去的颜色：侧栏那层玻璃盖在拉平亮度的桌面上（桌面只留一点色调）
    const sideLook = () => { const c = over(tok('--glass-side'), tok('--glass-lum')); return [tok('--paper-side'), c]; };
    const looks = [false, true].map(on => { inactive(on); return sideLook(); }); inactive(false);
    t.ok(looks.every(([p, s]) => near(p, s)), '侧栏色就是侧栏看上去的那个灰，窗口在后台时也跟着侧栏一起变', looks);
    await t.go('#/设置/外观', 900); await pick('侧栏色');
    await t.nav('公众号', 900);
    t.ok(isPaper($('.stage'), '--paper-side', 1), '选「侧栏色」：内容板上是一整张不透的纸，不透出桌面上下不一样的颜色', colors($('.stage'))[0]);

    // 对比度：详情里的次要小字，放在每种纸上——默认和最透两头、窗口在前台和后台——都过 4.5:1。
    // 底下按「桌面拉平到 glass-lum 的亮度、盖一层玻璃、再盖纸」算（桌面的颜色只留色调，不影响亮度）
    const bad = [];
    for (const back of [false, true]) {
      inactive(back);
      const muted = rgba(paint('var(--c-text-2)', 'color', $('.detail-pane'))), flat = tok('--glass-lum'), board = g => over(tok(g), flat);
      for (const p of PAPER.list) for (const a of [PAPER.MIN, p.默认 ?? PAPER.MAX]) {
        const under = p.种 === '透明' ? [board('--glass-content')]
          : p.色.map(s => { const c = tok(s.split(' ')[0]); c[3] *= a / 100; return over(c, board('--glass-content')); });
        under.forEach(u => { const r = ratio(muted, u); if (r < 4.5) bad.push(`${p.名} ${a}%${back ? '（后台）' : ''}：${r}`); });
      }
    }
    inactive(false);
    t.eq(bad, [], '详情里的次要小字在每种纸上（默认和最透、前台和后台）对比度都过 4.5:1');
  } finally {
    PAPER.setAlpha('米灰', 100); PAPER.choose('米灰'); inactive(false);
  }
  return t.done();
})()
