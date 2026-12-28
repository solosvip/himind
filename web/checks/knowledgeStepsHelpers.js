// 按存入顺序看一个主题用的小工具（knowledgeSteps.sh）：停在哪一步、右边写的和页上动到的对不对得上、换一步前后一样东西在窗口哪。
// 之后的式子用 window.__steps 里的函数；挑得出毛病的回一句写着差在哪的话，没有就回 true。
window.__steps = (() => {
  const q = (selector, root = document) => root.querySelector(selector);
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const box = (el) => el.getBoundingClientRect();
  const fine = (wrong) => wrong.length === 0 || wrong.join('；');
  const frames = (many) => new Promise((done) => {
    const tick = () => (many-- > 0 ? requestAnimationFrame(tick) : done());
    tick();
  });
  /** 等挪的、淡的都放完，滚动停住：连着六帧没动 */
  const calm = async () => {
    const moving = () => document.getAnimations().some((one) => one.playState === 'running' && one.effect.getTiming().iterations !== Infinity);
    for (let i = 0, same = 0, was = -1; i < 240 && same < 6; i++) {
      await frames(1);
      const top = q('.tp-scroll').scrollTop;
      same = top === was && !moving() ? same + 1 : 0;
      was = top;
    }
  };

  // 放的时候一步停这么久（useSteps.ts 的 HOLD）：检查里不干等，叫一声走一步
  const HOLD = 5200, due = new Map(), [later, cancel] = [window.setTimeout, window.clearTimeout];
  window.setTimeout = (run, ms, ...rest) => {
    const id = later.call(window, ms === HOLD ? () => {} : run, ms, ...rest);
    if (ms === HOLD) due.set(id, run);
    return id;
  };
  window.clearTimeout = (id) => {
    due.delete(id);
    cancel.call(window, id);
  };

  const stops = () => all('.tp-dock-row button').map((one) => one.textContent).join();
  /** 停在哪一颗上 */
  const at = () => all('.tp-dock-row [aria-checked=true]').map((one) => one.textContent).join();
  /** 正文一整页写着的字：走一遍回来该一个字不差 */
  const page = () => q('.tp-art').textContent;
  /** 一节里头一段话，不算叶子和旁边的数 */
  const words = (name) => {
    const section = all('.tp-sec').find((one) => q('h2', one)?.textContent === name), said = q('.tp-part p', section)?.cloneNode(true);
    all('.tp-mkb', said ?? document.createElement('p')).forEach((one) => one.remove());
    return said?.textContent.replace(/\s+/g, ' ').trim() ?? '没有这一段';
  };
  /** 这一步：右边一组一组写着几处、左边写着几条、页上有哪几节 */
  const now = () => ['.tp-step h4', '.tp-src h4', '.tp-art h2'].map((one) => all(one).map((el) => el.textContent).join('、')).join('｜');
  /** 点底下写着这个字的那一颗 */
  const go = async (name) => {
    all('.tp-dock-row button').find((one) => one.textContent === name).click();
    await calm();
    return now();
  };
  /** 右边列的每一处，点了页上都有一处亮一下、那一处标着是这一步动到的；页上标着的，右边都列着 */
  const paired = () => {
    const seen = new Set(), wrong = [];
    for (const row of all('.tp-got button')) {
      all('[data-flash]').forEach((one) => one.removeAttribute('data-flash'));
      row.click();
      const lit = all('.tp-art [data-flash]'), said = row.querySelector('span:not(.icon)').textContent.slice(0, 12);
      if (!lit.length) wrong.push(`「${said}」页上没有`);
      else if (!lit.some((one) => one.matches('[data-fresh]') || q('[data-fresh]', one))) wrong.push(`「${said}」页上没画出来`);
      for (const one of lit.flatMap((el) => [el, ...all('[data-claim]', el)])) one.dataset.claim?.split(' ').forEach((id) => seen.add(id));
    }
    for (const one of all('.tp-art [data-fresh][data-claim]')) {
      if (!one.dataset.claim.split(' ').some((id) => seen.has(id))) wrong.push(`页上画着「${one.textContent.slice(0, 12)}」，右边没列`);
    }
    return fine(wrong);
  };
  /** 页上写着这几个字的那一样，在窗口多高 */
  const topOf = (said) => {
    const el = all('.tp-art p, .tp-art li, .tp-art h2').find((one) => one.textContent.includes(said));
    return el ? box(el).top : NaN;
  };
  /** 滚到眼前头一样就是这几个字，换到另一步：它还在原来那么高 */
  const hold = async (said, name) => {
    const view = q('.tp-scroll');
    view.dispatchEvent(new WheelEvent('wheel', { deltaY: 1, bubbles: true }));
    view.scrollTop += topOf(said) - box(view).top - 20;
    await calm();
    const was = topOf(said), rolled = view.scrollTop;
    await go(name);
    if (rolled < 100) return `没滚下去，只有 ${rolled}`;
    return Math.abs(topOf(said) - was) <= 1.5 || `原来在 ${Math.round(was)}，换完在 ${Math.round(topOf(said))}`;
  };
  /** 一步步看时点页上写着这几个字的那一句：回到整页，点中的就是它，还在原来那么高 */
  const choose = async (said) => {
    const find = () => all('.tp-art .tp-say').find((one) => one.textContent.includes(said)), el = find(), was = box(el).top, id = el.dataset.claim;
    el.click();
    await calm();
    const on = q('.tp-art .tp-say[data-on]');
    return fine([
      at() !== '整页' && `停在 ${at()}`, on?.dataset.claim !== id && `点中的是「${on?.textContent}」`,
      Math.abs(box(find()).top - was) > 1.5 && `原来在 ${Math.round(was)}，后来在 ${Math.round(box(find()).top)}`,
      !!q('.tp-step') && '右边还是那一步', !q('.tp-thread path') && '没牵线',
    ].filter(Boolean));
  };
  /** 放着没有，停在哪 */
  const playing = () => `${{ on: '放着', off: '停着' }[q('.tp-dock-play').dataset.play]}，${at()}`;
  const press = async () => {
    q('.tp-dock-play').click();
    await calm();
    return playing();
  };
  /** 放着的：这一步停够了，往下走一步 */
  const tick = async () => {
    const [run] = due.values();
    due.clear();
    run?.();
    await calm();
    return run ? playing() : `没在等下一步，${playing()}`;
  };
  /** 光标在底下那一排里，按左右键：停在哪一颗，光标在不在它上面 */
  const arrow = async (...names) => {
    const seen = [];
    for (const name of names) {
      document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: `Arrow${name}`, bubbles: true, cancelable: true }));
      await calm();
      seen.push(document.activeElement.textContent === at() ? at() : `${at()}（光标在「${document.activeElement.textContent.slice(0, 6)}」）`);
    }
    return seen.join();
  };
  /** 底下那一条整个在窗口里、摆得下，几颗挨着排、不压着 */
  const docked = () => {
    const dock = box(q('.tp-dock')), pane = box(q('.tp'));
    const shown = all('.tp-dock button, .tp-dock-name, .tp-dock-turn > span').filter((one) => one.getClientRects().length);
    const wrong = shown.flatMap((one, i) => (i && box(one).left < box(shown[i - 1]).right - 0.5 ? [`「${one.textContent || one.ariaLabel}」压着前一颗`] : []));
    if (dock.left < pane.left || dock.right > pane.right || dock.bottom > pane.bottom) wrong.push('出了窗口');
    if (shown.some((one) => box(one).height > dock.height + 0.5)) wrong.push('有字折行了');
    return fine(wrong);
  };
  /** 出了页面的、左右压着的 */
  const crowded = () => {
    const pane = box(q('.tp')), boxes = ['.tp-src', '.tp-art', '.tp-lane > .tp-step'].map((one) => [one, q(one) && box(q(one))]).filter(([, one]) => one);
    const over = (p, r) => Math.min(p.right, r.right) - Math.max(p.left, r.left) > 1;
    const meet = boxes.flatMap(([a, p], i) => boxes.slice(i + 1).filter(([, r]) => over(p, r)).map(([b]) => `${a} 压着 ${b}`));
    return fine([...meet, ...boxes.filter(([, one]) => one.left < pane.left - 1 || one.right > pane.right + 1).map(([one]) => `${one} 出了页面`)]);
  };
  return { q, all, box, calm, stops, at, page, words, now, go, paired, hold, choose, playing, press, tick, arrow, docked, crowded };
})();
