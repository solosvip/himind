// 设置「外观」检查用的小工具（appearance.sh，第 1 段第 37 张工单；照新原型 检查/纸的不透明度.js 改写）：之后的式子用 window.__look 里的函数。
// 知识库几页量纸上的字（knowledgePaper.sh）也用这里的玻璃颜色和算法，只有一份。
window.__look = (() => {
  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
  const css = (el, key) => getComputedStyle(el)[key];
  // 颜色拆成 [r, g, b, 不透明度]：rgb()、rgba() 或 color(srgb …)（color-mix 算出来的是后一种）
  const rgba = (c) => {
    let m = c.match(/color\(srgb ([\d.e-]+) ([\d.e-]+) ([\d.e-]+)(?: \/ ([\d.]+))?\)/);
    if (m) return [m[1] * 255, m[2] * 255, m[3] * 255, m[4] ?? 1].map(Number);
    m = c.match(/rgba?\(([\d.]+),? ([\d.]+),? ([\d.]+)(?:,? \/? ?([\d.]+))?\)/);
    return m ? [m[1], m[2], m[3], m[4] ?? 1].map(Number) : null;
  };
  // 一块铺的纸面从上往下的颜色
  const colorsOf = (el) => (css(el, 'backgroundImage').match(/color\(srgb[^)]*\)|rgba?\([^)]*\)/g) ?? []).map(rgba);
  // 令牌在窗口里算出来是什么颜色（窗口在后台、纸透出玻璃那几组令牌都算进去）
  const probe = (prop, value, at = $('.win')) => {
    const i = document.createElement('i');
    i.style[prop] = value;
    at.append(i);
    const c = css(i, prop);
    i.remove();
    return c;
  };
  const tok = (name) => rgba(probe('backgroundColor', `var(${name})`));
  const text = (name) => rgba(probe('color', `var(${name})`));
  // 窗口外面（不受「纸透出玻璃」那一组影响）的令牌
  const plain = (name) => rgba(probe('color', `var(${name})`, document.body));
  const near = (a, b) => !!a && !!b && a.every((v, i) => Math.abs(v - b[i]) < (i === 3 ? 0.02 : 1.5));
  const isPaper = (el, token, alpha) => near(colorsOf(el)[0], [...tok(token).slice(0, 3), alpha]);
  const lum = (c) => {
    const [r, g, b] = c.slice(0, 3).map((v) => {
      v /= 255;
      return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  };
  const over = (front, back) => [0, 1, 2].map((i) => front[i] * front[3] + back[i] * (1 - front[3])).concat(1);
  const ratio = (a, b) => {
    const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m);
    return +((x + 0.05) / (y + 0.05)).toFixed(2);
  };

  // 只数「纸」那一组的：「公众号列表」两个小样图借的是同一副框子（.set-paper）
  const papers = () => $$('.settings [data-group="纸"] .set-paper');
  const names = () => papers().map((b) => b.textContent);
  const pick = (name) => papers().find((b) => b.textContent === name).click();
  const on = () => papers().find((b) => b.getAttribute('aria-checked') === 'true')?.textContent;
  const slider = () => $('.settings .set-slider .slider-input');
  const setValue = (v) => {
    const s = slider();
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(s, String(v));
    s.dispatchEvent(new Event('input', { bubbles: true }));
  };
  // 拖到半截（每一帧）；松手（定下来）
  const drag = (v) => setValue(v);
  const commit = (v) => {
    setValue(v);
    slider().dispatchEvent(new Event('change', { bubbles: true }));
  };
  const shown = () => $('.settings [data-row="不透明度"] .set-num')?.textContent;
  const group = (name) => $(`.settings [data-group="${name}"]`);
  const changes = () => window.__fakeShell.settings.changes;
  const win = () => $('.win');
  const see = () => win().hasAttribute('data-paper-see');
  // 跟着滚动位置走的（最底下那一条两头淡出）一直算在动，不看时间，不算
  const still = () => document.getAnimations().every((a) => a.timeline !== document.timeline);
  const listHidden = () => css($('.list-pane'), 'visibility') === 'hidden';
  const inactive = (yes) => (yes ? (win().dataset.inactive = '') : delete win().dataset.inactive);

  // 纸上次要小字、红字的对比度：底下是真窗口里量的底板玻璃（DESIGN.md「骨架」，量法在 实验/纸调透/）——窗口在前台时取后面是白的、
  // 黑的两头，在后台时是系统变平的那个灰——再盖纸；小字量到选中的那一行（再垫一层 c-select），
  // 红字量到设置的分组块、分组块上淡红底的按钮（鼠标停上去的样子）。不照「玻璃把桌面拉到一样亮」模拟：真窗口不是这样。
  const GLASS = { front: { 后面白: [0xde, 0xdb, 0xda, 1], 后面黑: [0x8c, 0x88, 0x87, 1] }, back: { 后台: [0xdd, 0xda, 0xd9, 1] } };
  const bad = [];
  let measured = 0;
  const measure = () => {
    for (const back of [false, true]) {
      inactive(back);
      // 量列表、详情、设置里真用的那一档（.stage 里换成了玻璃上那档灰）
      const inks = [
        ['小字', '--c-text-2', { 纸上: [], 选中的那一行: ['--c-select'] }],
        ['红字', '--c-danger-text', { 纸上: [], 分组块: ['--c-group'], 淡红底的按钮: ['--c-group', '--c-danger-soft', '--c-hover'] }],
      ].map(([what, ink, grounds]) => ({
        what,
        color: rgba(probe('color', `var(${ink})`, $('.stage'))),
        grounds: Object.entries(grounds).map(([where, names]) => ({ where, layers: names.map(tok) })),
      }));
      for (const [behind, glass] of Object.entries(back ? GLASS.back : GLASS.front)) {
        for (const c of colorsOf(win())) {
          measured += 1;
          const paper = over(c, glass);
          for (const { what, color, grounds } of inks) {
            for (const { where, layers } of grounds) {
              const r = ratio(color, layers.reduce((under, layer) => over(layer, under), paper));
              if (r < 4.5) bad.push(`${on()} ${shown()} ${behind} ${what} ${where}：${r}`);
            }
          }
        }
      }
    }
    inactive(false);
    return true;
  };
  // 量过几层纸面（每种纸、拉满和最透、前台后台、每种背景各算一回）：一层都没量到时对比度那条不算过
  const count = () => measured;
  // a 比 b 深
  const darker = (a, b) => lum(a) < lum(b);
  return {
    $, $$, css, rgba, colorsOf, tok, text, plain, near, darker, isPaper, papers, names, pick, on, slider, drag, commit, shown, group, changes,
    win, see, still, listHidden, inactive, measure, count, bad, GLASS, over, ratio,
  };
})();
