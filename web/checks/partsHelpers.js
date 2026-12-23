// 设计规范页上检查用的小工具：partsPage.sh 打开页面后把这一整段交给页面算一次，之后的式子用 window.__parts 里的函数。
window.__parts = (() => {
  const $ = (selector) => document.querySelector(selector);
  const $$ = (selector) => [...document.querySelectorAll(selector)];
  const part = (name) => $(`[data-part="${name}"]`);
  // 令牌算出来的颜色（和 getComputedStyle 读出来的写法一样，好直接比）
  const token = (name) => {
    const probe = document.createElement('div');
    probe.style.background = `var(${name})`;
    document.body.append(probe);
    const color = getComputedStyle(probe).backgroundColor;
    probe.remove();
    return color;
  };
  const px = (name) => parseFloat(getComputedStyle(document.documentElement).getPropertyValue(name));
  // 一个零件看上去的样子：底色、盖的那层、字色、下划线、阴影、透明度
  const look = (el, pseudo) => {
    const s = getComputedStyle(el, pseudo);
    return [s.backgroundColor, s.backgroundImage, s.color, s.textDecorationLine, s.boxShadow, s.opacity].join(' | ');
  };
  // 一直量到合格、又连着三次（隔 50 毫秒）一样为止，最多 3 秒；到点还不合格就交出最后量到的
  const lookUntil = async (find, ok) => {
    let now = look(find()), same = 1;
    for (const end = performance.now() + 3000; performance.now() < end && !(same >= 3 && ok(now));) {
      await new Promise((done) => setTimeout(done, 50));
      const next = look(find());
      same = next === now ? same + 1 : 1;
      now = next;
    }
    return now;
  };
  // 滚到窗口中间，等两帧（页面报完「滚了」），返回正中的坐标「x y」（给真鼠标用）。
  // 不等的话，机器忙时「滚了」可能晚于鼠标到：页面上的悬停说明照规矩一滚就收，鼠标又不再动，说明就一直不出
  const scrolled = () => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(() => done(true))));
  const center = async (el) => {
    el.scrollIntoView({ block: 'center', behavior: 'instant' });
    await scrolled();
    const r = el.getBoundingClientRect();
    return `${Math.round(r.left + r.width / 2)} ${Math.round(r.top + r.height / 2)}`;
  };
  const rows = () => $$('[data-part="list-row"]');
  const row = (i) => rows()[i];
  const rowBg = (i) => getComputedStyle(row(i), '::before').backgroundColor;
  const lineHeight = (el) => parseFloat(getComputedStyle(el).backgroundSize.split(' ').pop()) || 0;
  const radio = (group, text) => [...$(`[role="radiogroup"][aria-label="${group}"]`).querySelectorAll('[role="radio"]')].find((b) => b.textContent === text);
  const switchNamed = (label) => $(`[role="switch"][aria-label="${label}"]`);
  const searchField = () => part('search').closest('.search-field');
  // 页面上能点、能聚焦的东西里，比 hit-min 小的（看得见的才算）
  const tooSmall = () => {
    const min = px('--hit-min');
    return $$('button, [role="switch"], [role="radio"], input')
      .filter((el) => el.offsetParent)
      .map((el) => [el, el.getBoundingClientRect()])
      .filter(([, r]) => r.width < min - 0.01 || r.height < min - 0.01)
      .map(([el, r]) => `${el.getAttribute('aria-label') || el.textContent} ${Math.round(r.width)}×${Math.round(r.height)}`);
  };
  const tagButton = (text) => $$('button.tag').find((b) => b.textContent === text);
  // 按钮那一节写着的「点了 N 次」
  const clicks = () => Number(part('button-clicks').textContent.match(/\d+/)[0]);
  // 令牌算出来的阴影（和 getComputedStyle 读出来的写法一样）
  const shadow = (name) => {
    const probe = document.createElement('div');
    probe.style.boxShadow = `var(${name})`;
    document.body.append(probe);
    const value = getComputedStyle(probe).boxShadow;
    probe.remove();
    return value;
  };
  const box = (el) => el.getBoundingClientRect();
  // 不滚页面，返回 el 上某一点的坐标「x y」（fx、fy 是从左上角算起的几成；菜单开着时页面一滚它就关）；最后一次的坐标记在 last 里
  const state = { last: [0, 0] };
  const at = (el, fx = 0.5, fy = 0.5) => {
    const r = el.getBoundingClientRect();
    state.last = [Math.round(r.left + r.width * fx), Math.round(r.top + r.height * fy)];
    return state.last.join(' ');
  };
  const last = () => state.last;
  // 整个在窗口里，离四边至少 margin
  const inside = (el, margin) => {
    const r = el.getBoundingClientRect();
    const w = document.documentElement.clientWidth;
    const h = document.documentElement.clientHeight;
    return r.left >= margin - 0.5 && r.top >= margin - 0.5 && r.right <= w - margin + 0.5 && r.bottom <= h - margin + 0.5;
  };
  // 菜单：开着的那几层（淡出中的不算）、第 level 层里名字是 text 的那一项、高亮的那一项的名字
  const menus = () => $$('.menu:not([data-leaving])');
  const menuItem = (text, level = 0) => [...(menus()[level]?.querySelectorAll('.menu-item') ?? [])].find((b) => b.querySelector('.menu-name').textContent === text);
  const lit = (level = 0) => menus()[level]?.querySelector('.menu-item[data-highlighted] .menu-name')?.textContent ?? null;
  // 在右键菜单那一块上、窗口里的 (x, y) 那一点叫出右键菜单（真鼠标到不了窗口最角上，那里也不是这一块）
  const contextAt = (x, y) => part('context-area').dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: x, clientY: y, button: 2 }));
  const selectedRow = () => rows().find((r) => r.getAttribute('data-selected') === '');
  const tip = () => $('.tooltip');
  const tipOn = () => tip().hasAttribute('data-on');
  // 悬停说明没按预期出来时看当时发生了什么：从 watchTip() 起记下会让说明收起或换掉的事（鼠标进出哪个按钮、滚动、按键、按下、失去焦点）
  const tipEvents = [];
  const watching = { t0: 0, on: false };
  const watchTip = () => {
    tipEvents.length = 0;
    watching.t0 = performance.now();
    if (watching.on) return;
    watching.on = true;
    const name = (node) => (node instanceof Element ? node.closest('[data-part]')?.getAttribute('data-part') ?? node.tagName.toLowerCase() : String(node));
    const note = (event) => tipEvents.push(`${Math.round(performance.now() - watching.t0)}ms ${event.type} ${name(event.target)}`);
    for (const type of ['pointerover', 'pointerout', 'pointerdown', 'keydown', 'scroll']) document.addEventListener(type, note, true);
    window.addEventListener('blur', note);
    // 说明出来的那一刻也记一笔（tipWait 拿它和鼠标停上去的那一刻比）
    new MutationObserver(() => tipOn() && tipEvents.push(`${Math.round(performance.now() - watching.t0)}ms tip-on`)).observe(tip(), { attributes: true, attributeFilter: ['data-on'] });
  };
  // 从 watchTip() 起鼠标第一次停到 part 上，过了多少毫秒说明才出来；还没出来是 null（鼠标在按钮里的图标上挪一下还会再记一笔，所以取第一次）。
  // 判「不是一碰就冒」比这个时间差，不看检查那一刻说明在不在：机器忙时检查去看已经过了 0.6 秒，说明早该出来了（2026-12-02 CI 偶发过）
  const tipWait = (part) => {
    const at = (line) => Number(line.split('ms')[0]);
    const over = tipEvents.find((line) => line.endsWith(`pointerover ${part}`));
    const on = over && tipEvents.find((line) => line.endsWith('tip-on') && at(line) >= at(over));
    return on ? at(on) - at(over) : null;
  };
  const tipReport = (anchor) => JSON.stringify({
    on: tipOn(),
    text: tip().firstChild?.textContent ?? null,
    key: tip().querySelector('kbd')?.textContent ?? null,
    keyColor: tip().querySelector('kbd') ? getComputedStyle(tip().querySelector('kbd')).color : null,
    keyToken: token('--c-tip-key'),
    tip: box(tip()),
    anchor: box(anchor),
    focused: document.hasFocus(),
    events: tipEvents,
  });
  // 提示条：还在的那几条（在走的不算）、第 i 条上写着 label 的按钮
  const toasts = () => $$('.toast:not([data-leaving])');
  const toastAction = (i, label) => [...toasts()[i].querySelectorAll('button')].find((b) => b.textContent === label);
  // 提示条的表由检查拨（v0.4.675；电脑忙时一句命令要好几秒，4 秒的提示条看一眼都来不及）。holdToasts 以后出的，到点了先不走；
  // skipToasts(ms) 让它以为已经过了这么久；letToastsGo 放开，早该走的马上走。鼠标停着、焦点在上面的会自己停表，放开了还在才是真停住了
  const clock = { set: window.setTimeout, clear: window.clearTimeout, now: Date.now };
  const due = new Map();
  const holdToasts = () => {
    window.setTimeout = (run, ms, ...rest) => {
      const id = clock.set.call(window, ms === 4000 ? () => {} : run, ms === 4000 ? 2 ** 30 : ms, ...rest);
      if (ms === 4000) due.set(id, run);
      return id;
    };
    window.clearTimeout = (id) => { due.delete(id); clock.clear.call(window, id); };
    return true;
  };
  const skipToasts = (ms) => { Date.now = () => clock.now() + ms; return true; };
  const letToastsGo = () => {
    Object.assign(window, { setTimeout: clock.set, clearTimeout: clock.clear });
    Date.now = clock.now;
    for (const [id, run] of [...due]) { clock.clear.call(window, id); run(); }
    due.clear();
    return true;
  };
  // 提示条几时走：和另一只 ms 的表比，从它出来那一刻（写了 from 的从那件事）一起开始。两只表在同一页里，电脑卡住时一起晚，差多少才作数
  const race = {};
  const raceToasts = (ms, from) => {
    Object.assign(race, { started: false, timer: 0, gone: 0 });
    const start = () => { race.started = true; clock.set.call(window, () => { race.timer = clock.now(); }, ms); };
    const watch = new MutationObserver(() => {
      if (!from && !race.started && toasts().length) start();
      if (race.started && !race.gone && !toasts().length) { race.gone = clock.now(); watch.disconnect(); }
    });
    watch.observe(document.body, { childList: true, subtree: true, attributes: true });
    if (from) toasts()[0].addEventListener(from, start, { once: true });
    return true;
  };
  // 比那只表晚走多少毫秒（早走是负的）；还有一头没到是 null
  const raceGap = () => (race.timer && race.gone ? race.gone - race.timer : null);
  // 确认框：开着的那个（在淡出的不算）、上面写着 label 的按钮
  const dialog = () => $('.confirm-backdrop:not([data-leaving]) [role="alertdialog"]');
  const dialogButton = (label) => [...dialog().querySelectorAll('button')].find((b) => b.textContent === label);
  return {
    $, $$, part, token, shadow, px, look, lookUntil, scrolled, center, at, last, box, inside, rows, row, rowBg, lineHeight, radio, switchNamed, searchField,
    tagButton, clicks, tooSmall, menus, menuItem, lit, contextAt, selectedRow, tip, tipOn, watchTip, tipWait, tipReport, toasts, toastAction, dialog,
    dialogButton, holdToasts, skipToasts, letToastsGo, raceToasts, raceGap,
  };
})();
true;
