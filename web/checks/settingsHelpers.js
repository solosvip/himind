// 设置页（index.html 里的设置）上检查用的小工具：settingsPage.sh 打开页面后把这一整段交给页面算一次，之后的式子用 window.__set 里的函数。
window.__set = (() => {
  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
  const px = (name) => parseFloat(getComputedStyle(document.documentElement).getPropertyValue(name)) || 0;
  const box = (el) => el.getBoundingClientRect();
  // 令牌算出来的颜色（和 getComputedStyle 读出来的写法一样）
  const paint = (prop, value) => {
    const probe = document.createElement('i');
    probe.style[prop] = value;
    $('.win').append(probe);
    const c = getComputedStyle(probe)[prop];
    probe.remove();
    return c;
  };
  const color = (name) => paint('color', `var(${name})`);
  const bg = (name) => paint('backgroundColor', `var(${name})`);
  const shadow = (name) => paint('boxShadow', `var(${name})`);
  const css = (el, key) => getComputedStyle(el)[key];
  // 画出来了（不是 display: none，也不在藏着的那一块里）
  const visible = (el) => !!el && el.getClientRects().length > 0;
  // 一块里看得见的东西占的上下范围；套在里面的一行、填字的那一条只是盒子，量它们里面的
  const span = (el) => {
    const boxes = [...el.querySelectorAll("*:not(.set-row, .set-fill-in)")].map(box).filter((b) => b.width && b.height);
    return { top: Math.min(...boxes.map((b) => b.top)), bottom: Math.max(...boxes.map((b) => b.bottom)) };
  };
  const rgba = (c) => c.match(/[\d.]+/g).map(Number);
  const lum = (c) => {
    const [r, g, b] = c.slice(0, 3).map((v) => {
      v /= 255;
      return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  };
  const over = (front, back) => {
    const a = front[3] ?? 1;
    return [0, 1, 2].map((i) => front[i] * a + back[i] * (1 - a));
  };
  const ratio = (a, b) => {
    const [x, y] = [lum(a), lum(b)].sort((m, n) => n - m);
    return (x + 0.05) / (y + 0.05);
  };
  const fake = () => window.__fakeShell;
  const settings = () => fake().settings;
  const sent = (type) => fake().sent.filter((m) => m.type === type);
  const puts = () => fake().sent.filter((m) => m.type === 'request' && m.method === 'PUT');
  const slider = () => $('.settings .slider-input');
  const title = () => $('.list-pane .tb-h')?.textContent ?? '';
  const row = (name) => $(`.settings [data-row="${name}"]`);
  const group = (name) => $(`.settings [data-group="${name}"]`);
  const tab = (name) => $(`.sb [data-tab="${name}"]`);
  // 「收集」里点进去的四页：浏览器插件、iPhone、Telegram、GitHub 星标（点那一行的「设置」「管理」）
  const ENTRANCES = ['浏览器插件', 'iPhone', 'Telegram', 'GitHub 星标'];
  const enter = (name) => $('.set-end button', row(name))?.click();
  // 点进去以后工具栏上写的页名（侧栏里的页就写自己的名字）
  const TITLES = { 浏览器插件: 'Chrome 插件「保存一切」', iPhone: 'iPhone 快捷指令', Telegram: 'Telegram 机器人',
    'GitHub 星标': 'GitHub 星标' };
  // 等这一页画好、停稳：页名对上，要的数据都回来了（产品自己标的 data-waiting 没了），有尽头的动画放完，字和高低连着 6 帧没变。
  // 10 秒还没停稳就报出来
  const settled = async (name) => {
    const frame = () => new Promise((done) => { requestAnimationFrame(() => done()); setTimeout(done, 50); });
    const moving = (one) => one.playState === 'running' && one.effect?.getComputedTiming().endTime !== Infinity;
    const look = () => {
      const page = $('.settings');
      if (!page || title() !== name || page.hasAttribute('data-waiting') || document.getAnimations().some(moving)) return null;
      return `${page.textContent}|${page.scrollHeight}|${page.clientWidth}`;
    };
    let same = 0, last = null;
    for (const end = performance.now() + 10000; same < 6;) {
      if (performance.now() > end) throw new Error(`设置「${name}」10 秒还没停稳，现在是「${title()}」`);
      await frame();
      const now = look();
      same = now !== null && now === last ? same + 1 : 0;
      last = now;
    }
  };
  // 等到成立为止，最多 10 秒；等不到也往下走，让后面的检查说哪里不对
  const until = async (ok) => {
    for (const end = performance.now() + 10000; performance.now() < end && !ok();) await new Promise((done) => setTimeout(done, 30));
  };
  // 换到一页（侧栏里的，或「收集」里点进去的四页），等它画好、停稳
  const goPage = async (name) => {
    if (TITLES[name]) {
      tab('收集').click();
      await settled('收集');
      enter(name);
    } else tab(name).click();
    await settled(TITLES[name] ?? name);
    return true;
  };
  // 一页一页点开看：侧栏的每一页，再加上「收集」里点进去的四页；每一页画好以后叫一回 see(页名)
  const eachPage = async (see) => {
    const tabs = $$('[data-tab]').filter((el) => el.tagName === 'BUTTON').map((el) => el.dataset.tab);
    for (const name of [...tabs, ...ENTRANCES]) {
      await goPage(name);
      see(name);
    }
  };
  const navGroups = () => {
    const out = [];
    for (const el of $$('.set-nav-list > *')) {
      if (el.classList.contains('set-nav-sec')) out.push([el.textContent, []]);
      else if (el.dataset.tab) (out.at(-1) ?? out[out.push(['', []]) - 1])[1].push(el.dataset.tab);
    }
    return out;
  };
  const key = (code, k, mods = {}) =>
    window.dispatchEvent(new KeyboardEvent('keydown', { code, key: k, metaKey: true, bubbles: true, cancelable: true, ...mods }));
  // 往一个框里填字（像用户打进去的一样，React 认得）
  const type = (input, text) => {
    const set = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
    set.call(input, text);
    input.dispatchEvent(new Event('input', { bubbles: true }));
    return true;
  };
  const search = (text) => type($('.set-nav input'), text);
  // 每张卡片里第一行、最后一行离卡片边多远
  const tight = () =>
    $$('.settings .set-card')
      .map((card) => {
        const kids = [...card.children].filter((k) => box(k).height);
        const top = span(kids[0]).top - box(card).top;
        const bottom = box(card).bottom - span(kids.at(-1)).bottom;
        const min = px('--sp-12') - 0.5;
        return top < min || bottom < min ? `${(kids[0].textContent || '').slice(0, 8)}…：上 ${Math.round(top)}、下 ${Math.round(bottom)}` : null;
      })
      .filter(Boolean);
  const groupGaps = () => {
    const groups = $$('.settings > .set-group');
    return groups.slice(1).map((g, i) => Math.round(box(g).top - box(groups[i]).bottom));
  };
  // 组标题的字到分组块（ⓘ 比字高一点，不算）
  const headToCard = () => $$('.settings .set-group-h').map((h) => Math.round(box(h.nextElementSibling).top - box($('.set-group-t', h)).bottom));
  // 设置内容区里一个字号令牌的粗细和字号（「600 14px/20px …」→ ['600', '14px']）
  const scopedFont = (name) => {
    const [weight, sizes] = getComputedStyle($('.settings')).getPropertyValue(name).trim().split(' ');
    return [weight, sizes.split('/')[0]];
  };
  // 组标题和它后面 ⓘ 的写法和对齐
  const headProblems = () =>
    $$('.settings .set-group-h')
      .map((h) => {
        const t = $('.set-group-t', h);
        const info = $('.set-info', h);
        const left = Math.round(box(h.nextElementSibling).left + px('--sp-16'));
        const problems = [];
        // 字号照「设置页的字」那组令牌（只在设置的内容区里生效，比别处大一号）
        const [weight, size] = scopedFont('--type-ui-strong');
        if (css(t, 'fontSize') !== size || css(t, 'fontWeight') !== weight || css(t, 'color') !== color('--c-text')) problems.push('标题样式');
        if (Math.round(box(t).left) !== left) problems.push('标题没对齐行里的字');
        const mid = (el) => box(el).top + box(el).height / 2;
        if (info && (Math.abs(mid(info) - mid(t)) > 0.5 || !info.getAttribute('aria-label'))) problems.push('ⓘ 没和标题在一条线上或念不出说明');
        if (info && box(info).left < box(t).right) problems.push('ⓘ 不在标题后面');
        const first = $('.set-label, .set-steps li', h.nextElementSibling);
        if (first && Math.round(box(first).left) < left) problems.push('行里的字比标题靠左');
        return problems.length ? `${t.textContent}：${problems.join('、')}` : null;
      })
      .filter(Boolean);
  // 设置页里该用玻璃上那档灰的小字
  const glassText = () =>
    $$('.settings :is(.set-desc, .set-mono, .set-val, .set-foot, .slider-ends, .set-store-legend)').filter((x) => box(x).width && box(x).height);
  // 页面比窗口宽、有东西伸出卡片
  const overflow = () => {
    const out = [];
    const scroller = $('.list-pane .scroller');
    if (scroller.scrollWidth > scroller.clientWidth + 1) out.push(`横着能滚：${scroller.scrollWidth} > ${scroller.clientWidth}`);
    for (const card of $$('.settings .set-card')) {
      const b = box(card);
      // 下拉框、输入框、时间段也算（待定第 77 张：窄了是它们伸出灰块）
      const parts = '.set-label, .set-desc, .set-end, .button, .set-val, .set-mono, .slider, .set-store-legend li, .set-link, .select, .text-input, .set-time';
      for (const el of $$(parts, card)) {
        const e = box(el);
        if (e.width && (e.right > b.right + 0.5 || e.left < b.left - 0.5)) out.push(`${el.className}「${el.textContent.slice(0, 10)}」伸出了卡片`);
      }
    }
    for (const mark of $$('.settings .set-row > .status-mark + .set-text')) {
      const dot = mark.previousElementSibling;
      if (box(mark).width && box(dot).bottom <= box(mark).top + 0.5) out.push(`「${mark.textContent.slice(0, 10)}」左边的状态标记单独占了一行`);
    }
    for (const r of $$('.settings .set-row')) {
      const text = $('.set-text', r);
      const end = $('.set-end', r);
      if (text && end && box(end).top < box(text).bottom - 1 && box(end).left < box(text).right - 1 && box(text).width) {
        const words = $$('.set-label, .set-desc', text).map(box);
        if (words.some((w) => w.right > box(end).left + 0.5 && w.bottom > box(end).top + 0.5 && w.top < box(end).bottom - 0.5)) out.push(`「${r.textContent.slice(0, 10)}」字和按钮叠在一起`);
      }
    }
    return out;
  };
  // 控件掉到文字下面的那几行（行名，没写行名的取头 12 个字）：设置那一栏太窄时，下拉框、按钮被挤到说明下面
  const dropped = () => $$('.settings .set-row').filter((r) => {
    const text = $(':scope > .set-text', r), end = $(':scope > .set-end', r);
    return text && end && box(end).width && box(end).top >= box(text).bottom - 2;
  }).map((r) => (r.dataset.row || $('.set-text', r).textContent).slice(0, 12));
  // 记下页面上用 .animate() 放的动画（看减少动态效果时只变透明度）
  const animations = [];
  const watch = () => {
    animations.length = 0;
    if (Element.prototype.__watched) return;
    const original = Element.prototype.animate;
    Element.prototype.animate = function (frames, timing) {
      animations.push({ el: this.className, frames: JSON.parse(JSON.stringify(frames)) });
      return original.call(this, frames, timing);
    };
    Element.prototype.__watched = true;
  };
  const moves = (frames) => frames.some((f) => f.transform && f.transform !== 'none');
  // 滑块圆钮在某个状态下的那条样式（浏览器的 getComputedStyle 读不出圆钮）
  const thumbRule = (state) => {
    for (const sheet of document.styleSheets) {
      for (const rule of sheet.cssRules) {
        if (rule.selectorText === `.slider-input${state}::-webkit-slider-thumb`) return rule.style.boxShadow;
      }
    }
    return '';
  };
  const center = (el) => {
    const b = box(el);
    return `${Math.round(b.left + b.width / 2)} ${Math.round(b.top + b.height / 2)}`;
  };
  // 滑块上某一档的位置（照浏览器自带滑块的算法：圆钮中心从轨道左边留半个圆钮开始）
  const at = (value) => {
    const b = box(slider());
    const knob = px('--slider-knob');
    const { min, max } = slider();
    return `${Math.round(b.left + knob / 2 + ((value - min) / (max - min)) * (b.width - knob))} ${Math.round(b.top + b.height / 2)}`;
  };
  // 列表那一栏的样子（离开设置后要和进去之前一样，设置的样式不带坏列表）
  const listLook = () => {
    const pane = $('.list-pane');
    return JSON.stringify([pane.className, Math.round(box(pane).width), css($('.list-pane .scroller'), 'backgroundColor'), css($('.item-row'), 'backgroundColor'), Math.round(box($('.item-row')).width)]);
  };
  return {
    listLook, $, $$, px, box, color, bg, shadow, css, visible, span, rgba, over, ratio, fake, settings, sent, puts, slider,
    title, row, group, tab, enter, until, goPage, eachPage, navGroups, key, type, search,
    tight, groupGaps, headToCard, headProblems, glassText, overflow, dropped, watch, animations, moves, thumbRule, center, at,
  };
})();
