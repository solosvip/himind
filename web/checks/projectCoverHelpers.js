// 换封面的检查（projectCover.sh）在页面里用的小工具：打开项目、小面板里的几格、详情和墙上那两张封面各画着什么。
window.__cv = (() => {
  const S = window.__shell;
  const go = () => S.$('.sb-nav [data-source="github"]').click();
  const open = (name) => S.$$('.project-list .note-card').find((one) => one.querySelector('.project-name').textContent === name).click();
  const act = () => S.$('.detail-pane .cover-act');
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
  const toast = () => S.$('.toast:not([data-leaving]) .toast-message')?.textContent ?? null;
  const rect = (el) => el.getBoundingClientRect();
  /** 按钮离封面右边、下边多远 */
  const corner = () => {
    const [button, cover] = [rect(act()), rect(S.$('.project-detail-cover'))];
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
  // 从现在起一帧一帧看两处封面：__bare 是哪一帧没有一张盖满的（露出灰底），__faint 是正淡进来的
  const watch = () => {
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
  return { go, open, act, cells, says, worn, both, still, charts, toast, corner, even, inside, watch };
})();
true;
