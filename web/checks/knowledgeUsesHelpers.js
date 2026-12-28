// 主题页「相关资源」用的小工具（knowledgeUses.sh）：列着哪几组哪几个、放不放得下、收起来和长出来的路上别的东西怎么挪。
// 之后的式子用 window.__uses 里的函数；挑得出毛病的回一句写着差在哪的话，没有就回 true。
window.__uses = (() => {
  const q = (selector, root = document) => root.querySelector(selector);
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const box = (el) => el.getBoundingClientRect();
  const wait = (ms) => new Promise((done) => setTimeout(done, ms));
  const fine = (wrong) => wrong.length === 0 || wrong.join('；');
  const view = () => q('.tp-scroll');

  /** 一组一组写着哪几个 */
  const listed = () => all('.tp-use').map((one) => `${q('h3', one).textContent}：${all('li b', one).map((b) => b.textContent).join('、')}`).join('｜');
  const rowOf = (name) => all('.tp-use li').find((one) => q('b', one).textContent === name);
  /** 一行里写着这个字的那颗按钮 */
  const button = (name, said) => all('button', rowOf(name)).find((one) => one.textContent === said);
  /** 目录里写着哪几节 */
  const outline = () => all('.tp-toc li').map((one) => one.textContent).join('、');
  /** 滚到 el 离正文顶上 from 那么远 */
  const roll = async (el, from) => {
    view().dispatchEvent(new WheelEvent('wheel', { deltaY: 1, bubbles: true }));
    view().scrollTop += box(el).top - box(view()).top - from;
    await wait(100);
  };

  /** 字不钻到按钮底下、右边都到这一栏的边上；没露全的那段底下才有「展开全文」 */
  const fits = () => {
    const wrong = [], edge = box(q('[data-head=uses]')).right;
    const lines = (el) => {
      const range = document.createRange();
      range.selectNodeContents(el);
      return [...range.getClientRects()].filter((one) => one.width > 0);
    };
    const over = (el, cover) => lines(el).some((one) => one.right > cover.left + 1 && one.bottom > cover.top + 1 && one.top < cover.bottom - 1);
    for (const row of all('.tp-use li')) {
      const name = q('b', row).textContent, open = q('.tp-use-row > .button', row), template = q('.tp-tpl', row);
      if (open && all('.tp-use-say > *', row).some((one) => over(one, box(open)))) wrong.push(`「${name}」的字压着「打开」`);
      if (open && Math.abs(box(open).right - edge) > 1) wrong.push(`「${name}」的「打开」没到边`);
      if (!template) continue;
      const inside = q('.tp-tpl-in', template), more = q('.tp-tpl-more', template);
      if (over(q('pre', template), box(q('.button', template)))) wrong.push(`「${name}」的模板钻到「复制」底下`);
      if (Math.abs(box(template).right - edge) > 1) wrong.push(`「${name}」的模板没到边`);
      if ((inside.scrollHeight > inside.clientHeight + 1) !== (more?.textContent === '展开全文')) wrong.push(`「${name}」露没露全和「展开全文」对不上`);
    }
    return fine(wrong);
  };

  /** 做这件事的路上每一帧记一下 read 读到的数。界面先排它自己那一帧要做的，再排这里的 */
  const watch = async (act, read, ms = 700) => {
    const seen = [read()], from = performance.now();
    act();
    await wait(0);
    await new Promise((done) => {
      const tick = () => {
        seen.push(read());
        if (performance.now() - from < ms) requestAnimationFrame(tick);
        else done();
      };
      requestAnimationFrame(tick);
    });
    return seen.filter((one) => one !== null);
  };
  /** 做这件事的路上，这一样只往一个方向挪到新的地方 */
  const oneWay = async (act, find) => {
    const seen = await watch(act, () => (find() ? box(find()).top : null)), ends = [seen[0], seen.at(-1)];
    const [low, high] = [Math.min(...ends) - 1, Math.max(...ends) + 1], out = seen.find((one) => one < low || one > high);
    return out === undefined || `从 ${ends.join(' 到 ')}，半路到过 ${out}`;
  };
  /** 做这件事的路上，这一样一直在原处 */
  const still = async (act, find) => {
    const seen = await watch(act, () => box(find()).top), far = Math.max(...seen.map((one) => Math.abs(one - seen[0])));
    return far < 2 || `挪了 ${far}`;
  };
  /** 动作放慢到五分之一，做这件事的路上，这一样有几种高（一下子就没了的只有头尾两种） */
  const heights = async (act, find) => {
    document.documentElement.style.setProperty('--t-control', '1200');
    const seen = await watch(act, () => (find() ? Math.round(box(find()).height) : 0), 1800);
    document.documentElement.style.removeProperty('--t-control');
    return new Set(seen).size;
  };

  return { q, all, listed, rowOf, button, outline, roll, fits, oneWay, still, heights };
})();
