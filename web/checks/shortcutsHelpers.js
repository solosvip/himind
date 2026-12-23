// 设置「快捷键」上检查用的小工具：shortcuts.sh 打开页面后把这一整段交给页面算一次，之后的式子用 window.__keys 里的函数。
window.__keys = (() => {
  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => [...root.querySelectorAll(selector)];
  const row = (name) => $(`.settings [data-row="${name}"]`);
  const step = (name) => row(name)?.dataset.step;
  // 一行右边写的键：一颗一颗的字；没有快捷键是「未设置」
  const keys = (name) => $$('.key-field .key', row(name)).map((one) => one.textContent).join(' ') || $('.key-none', row(name))?.textContent || '';
  const hint = (name) => $('.key-hint', row(name))?.textContent ?? '';
  const wrong = (name) => $('.key-hint', row(name))?.dataset.tone === 'error';
  const asking = (name) => $('.key-ask', row(name))?.textContent ?? '';
  const button = (name, label) => $$('button', row(name)).find((one) => one.textContent === label || one.getAttribute('aria-label') === label);
  const open = (name) => $('.key-field', row(name)).click();
  // 按一组键：「cmd+KeyF」；down 只按住不松
  const event = (type, combo, target = document.activeElement ?? document.body) => {
    const parts = combo.split('+');
    const code = parts.pop();
    const held = { ctrlKey: parts.includes('ctrl'), altKey: parts.includes('alt'), shiftKey: parts.includes('shift'), metaKey: parts.includes('cmd') };
    const one = new KeyboardEvent(type, { code, key: /^Key/.test(code) ? code.slice(3).toLowerCase() : code, ...held, bubbles: true, cancelable: true });
    target.dispatchEvent(one);
    return one.defaultPrevented;
  };
  const press = (combo, target) => event('keydown', combo, target);
  const hold = () => window.dispatchEvent(new KeyboardEvent('keydown', { code: 'MetaLeft', key: 'Meta', metaKey: true, bubbles: true, cancelable: true }));
  const release = () => window.dispatchEvent(new KeyboardEvent('keyup', { code: 'MetaLeft', key: 'Meta', metaKey: false, bubbles: true, cancelable: true }));
  // 所有行、组标题、卡片的位置：每一步都和没点的时候逐个比，差一点都算跳了
  const places = () => JSON.stringify($$('.set-row, .set-group-h, .set-card').map((one) => { const b = one.getBoundingClientRect(); return [Math.round(b.top * 10), Math.round(b.height * 10)]; }));
  const keep = () => { window.__places = places(); return true; };
  const still = () => places() === window.__places;
  // 这一行里：都在一条线上（差不到半个像素）、不互相压着、不伸出行去
  const tidy = (name) => {
    const r = row(name).getBoundingClientRect();
    const kids = [...$('.set-end', row(name)).children].map((one) => one.getBoundingClientRect()).filter((b) => b.width);
    return kids.every((b, n) => Math.abs((b.top + b.bottom) / 2 - (r.top + r.bottom) / 2) < 0.6 && b.left >= r.left && b.right <= r.right && (n === 0 || b.left >= kids[n - 1].right));
  };
  // 点一行、按一组键、走完一遍，每一步都量一回；回出问题的是哪几步
  const walk = async (name) => {
    // 等这一步画完：先 0.12 秒（假后台回话比它快），有尽头的动画放完，再两帧。原来每步死等 0.26 秒，十五趟下来 43 秒
    const frame = () => new Promise((done) => requestAnimationFrame(() => done()));
    const moving = (one) => one.playState === 'running' && one.effect?.getComputedTiming().endTime !== Infinity;
    const wait = async () => {
      await new Promise((done) => setTimeout(done, 120));
      for (const end = performance.now() + 3000; performance.now() < end && document.getAnimations().some(moving);) await frame();
      await frame();
      await frame();
    };
    row(name).scrollIntoView({ block: 'center', behavior: 'instant' });
    await wait();
    keep();
    const bad = [];
    const look = async (what) => { await wait(); if (!still()) bad.push(`${what}：跳了`); if (!tidy(name)) bad.push(`${what}：没对齐`); };
    open(name); await look('点开');
    hold(); await look('按住');
    press('cmd+KeyQ'); await look('系统占用');
    press('cmd+KeyF'); await look('撞键');
    button(name, '替换').click(); await look('替换');
    open(name); await look('再点开');
    press('Escape'); await look('取消');
    window.__fakeShell.settings.changes.length = 0;
    button(name, '恢复默认').click(); await look('恢复默认');
    row('在此页中搜索').querySelector('[aria-label=恢复默认]').click(); await look('搜索的也恢复');
    return bad.join('；') || 'ok';
  };
  const changes = () => window.__fakeShell.settings.changes.filter((one) => 'shortcuts' in one).map((one) => one.shortcuts);
  const last = () => JSON.stringify(changes().at(-1) ?? null);
  const toast = () => $$('.toast:not([data-leaving]) .toast-message').at(-1)?.textContent ?? '';
  const toastAct = (label) => $$('.toast:not([data-leaving]) .toast-action').filter((one) => one.textContent === label).at(-1);
  // 报给外框的最后一份菜单里，某一项的键
  const menuKey = (id) => window.__fakeShell.sent.filter((one) => one.type === 'menu').at(-1)?.keys[id];
  const starred = () => $('.item-row[data-selected] [data-act=star]')?.getAttribute('aria-pressed');
  const starTip = () => $('.item-row[data-selected] [data-act=star]')?.dataset.tipKey ?? '';
  return { $, $$, row, step, keys, hint, wrong, asking, button, open, press, hold, release, places, keep, still, tidy, walk, changes, last, toast, toastAct, menuKey, starred, starTip };
})();
