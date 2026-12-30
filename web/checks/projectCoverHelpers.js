// 换封面、重做封面的检查（projectCover.sh、projectRedraw.sh）在页面里用的小工具：打开项目、小面板里的几格、详情和墙上那两张封面各画着什么。
window.__cv = (() => {
  const S = window.__shell;
  const go = () => S.$('.sb-nav [data-source="github"]').click();
  const open = async (name) => (await S.bring(name)).click();
  const act = (what = 'change') => S.$(`.detail-pane .cover-act[data-act="${what}"]`);
  const cells = () => [...S.$$('.panel:not([data-leaving]) .cover-choice')];
  const says = () => cells().map((one) => one.innerText.trim()).join('|');
  const worn = () => cells().findIndex((one) => one.getAttribute('aria-pressed') === 'true');
  const boxes = () => ['.project-detail-cover > .picture', '.note-card[data-selected] .picture'].map((where) => S.$(where));
  // 正在换的时候画着两张，最上面的是新的
  const top = (box) => [...box.querySelectorAll('img')].at(-1)?.src;
  /** 详情、墙上画的都是第 n 格那张 */
  const both = (n) => boxes().every((box) => top(box) === top(cells()[n]));
  /** 两处都换完了 */
  const still = () => boxes().every((box) => box.querySelectorAll('img').length === 1 && ['shown', 'fading'].includes(box.dataset.phase));
  /** 两处里有几处画着星图 */
  const charts = () => boxes().filter((box) => 'starChart' in box.dataset).length;
  const toast = () => S.$$('.toast:not([data-leaving]) .toast-message').at(-1)?.textContent ?? null;
  const rect = (el) => el.getBoundingClientRect();
  /** 最右边那颗（「重做封面」，在画的时候是写着进度的那颗）离封面右边、下边多远 */
  const corner = () => {
    const [button, cover] = [rect(S.$('.detail-pane .cover-row > :last-child')), rect(S.$('.project-detail-cover'))];
    return [cover.right - button.right, cover.bottom - button.bottom];
  };
  const even = () => {
    const all = cells().map((one) => rect(one.firstElementChild));
    return all.every((one) => Math.abs(one.width - 2 * one.height) < 0.5 && one.width === all[0].width);
  };
  const inside = () => {
    const panel = rect(S.$('.panel'));
    return panel.left >= 0 && panel.top >= 0 && panel.right <= innerWidth && panel.bottom <= innerHeight;
  };
  // 从现在起一帧一帧看两处封面：__bare 是哪一帧没有一张盖满的（露出灰底），__faint 是正淡进来的。
  // 淡进来放长到一秒多：平时不到两百毫秒，机器正好卡在那一下，一帧都没画，就数成没有淡（待定第 264 张）
  const watch = () => {
    document.documentElement.style.setProperty('--t-swap', '1200');
    Object.assign(window, { __bare: 0, __faint: 0 });
    const step = () => {
      for (const box of boxes()) {
        const seen = [...box.querySelectorAll('img')].map((one) => (one.complete ? Number(getComputedStyle(one).opacity) : 0));
        if (!seen.includes(1)) window.__bare += 1;
        if (seen.some((one) => one > 0 && one < 1)) window.__faint += 1;
      }
      window.__watching = requestAnimationFrame(step);
    };
    cancelAnimationFrame(window.__watching);
    step();
  };
  /** 看完了：不再数，淡进来改回平时那么快 */
  const unwatch = () => {
    cancelAnimationFrame(window.__watching);
    document.documentElement.style.removeProperty('--t-swap');
  };
  // —— 重做
  /** 加一个图片生成模型；used：选给「重做封面」；parallel：最多同时画几张 */
  const model = (used = true, parallel = 1) => {
    const { ai } = window.__fakeShell;
    ai.models = [...ai.models, { id: 'm00000009', name: '画封面', url: 'https://draw.example.com/v1', model: 'draw-1', image: { price: 0.24, parallel } }];
    if (used) ai.uses = { ...ai.uses, projectCover: 'm00000009' };
  };
  const shows = (el) => (el && getComputedStyle(el).opacity === '1' ? el.textContent : null);
  /** 封面上写着画到哪了，没写是 null */
  const drawing = () => shows(S.$('.detail-pane .cover-state'));
  const trouble = () => shows(S.$('.detail-pane .cover-trouble > p'));
  const troubleAct = (n) => S.$$('.detail-pane .cover-trouble-act')[n];
  /** 侧栏底部那一行 */
  const task = () => S.$('.sb-task-row[data-task="covers"]')?.textContent ?? null;
  const picture = () => top(boxes()[0]);
  // —— 几个一起（第 18 张）
  const tile = (name) => S.$$('.home-tile:not([data-leaving])').find((one) => one.querySelector('.project-name')?.textContent === name);
  const shown = () => S.$$('.menu:not([data-leaving]) .menu-item');
  const entries = () => shown().map((one) => one.querySelector('.menu-name').textContent);
  const choose = (text) => shown().find((one) => one.querySelector('.menu-name').textContent === text).click();
  const mouse = (what, more) => new MouseEvent(what, { bubbles: true, cancelable: true, ...more });
  const menu = (name) => tile(name).dispatchEvent(mouse('contextmenu', { clientX: 700, clientY: 400 }));
  /** 按着 ⌘ 一个一个点，中间等画面换好，和人点一样 */
  const pick = (...names) => {
    const click = (name) => tile(name).dispatchEvent(mouse('click', { metaKey: true }));
    names.forEach((name, k) => setTimeout(() => click(name), k * 120));
    return true;
  };
  const ask = () => S.$('.confirm:not([data-leaving])')?.innerText.replace(/\s+/g, ' ') ?? null;
  const answer = (text) => S.$$('.confirm:not([data-leaving]) button').find((one) => one.textContent === text).click();
  const many = { tile, entries, choose, menu, pick, ask, answer };
  const one = { model, drawing, trouble, troubleAct, task, picture, go, open, act, cells, says, worn, both };
  return { ...many, ...one, still, charts, toast, corner, even, inside, watch, unwatch };
})();
true;
