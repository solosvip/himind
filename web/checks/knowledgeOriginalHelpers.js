// 看一条收藏原文那一页用的小工具（knowledgeOriginal.sh）：画着线的是哪几个字、叶子长在哪、旁边的理由对着哪一句、点一处什么跟着亮。
// 之后的式子用 window.__original 里的函数；挑得出毛病的回一句写着差在哪的话，没有就回 true。
window.__original = (() => {
  const q = (selector, root = document) => root.querySelector(selector);
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const box = (el) => el.getBoundingClientRect();
  const middle = (at) => (at.top + at.bottom) / 2;
  const fine = (wrong) => wrong.length === 0 || wrong.join('；');
  const frames = (many) => new Promise((done) => {
    const tick = () => (many-- > 0 ? requestAnimationFrame(tick) : done());
    tick();
  });
  /** 等滚动停住：连着六帧没动 */
  const still = async () => {
    const view = q('.tp-scroll');
    for (let i = 0, same = 0, was = -1; i < 240 && same < 6; i++) {
      await frames(1);
      same = view.scrollTop === was ? same + 1 : 0;
      was = view.scrollTop;
    }
  };
  /** 第几处画着线的几截字 */
  const bits = (note) => all(`.or-bit[data-note~="${note}"]`);
  /** 几处批注的号，从前到后；几句叠着的算里面那一句 */
  const notes = () => [...new Set(all('.or-bit').map((one) => Number(one.dataset.note.split(' ')[0])))].sort((a, b) => a - b);
  /** 每一处画着线的字，一截截接起来 */
  const said = () => notes().map((note) => bits(note).map((one) => one.textContent).join(''));
  /** 叶子长在自己那句说完的地方：同一行、紧跟着最后一个字 */
  const leaves = () => fine(notes().flatMap((note) => {
    const last = [...bits(note).at(-1).getClientRects()].at(-1), leaf = box(q(`.or-line .tp-mkb[data-note="${note}"]`));
    const gap = leaf.left - last.right, off = middle(leaf) - middle(last);
    return Math.abs(off) > 4 || gap < -1 || gap > 24 ? [`第 ${note} 处的叶子离字 ${Math.round(gap)}，高低差 ${Math.round(off)}`] : [];
  }));
  /** 旁边的理由：一处一条，先后和原文一样，谁也不压着谁；牵着的线从那一句的那一行起，到它自己的题目 */
  const reasons = () => {
    const page = box(q('.tp-in')), rows = all('.or-notes > .or-note').map((el) => ({ note: Number(el.dataset.note), at: box(el), head: box(q('header', el)) }));
    const down = [...rows].sort((a, b) => a.at.top - b.at.top), first = (note) => bits(note)[0].getClientRects()[0];
    const wrong = down.flatMap((row, i) => {
      const was = down[i - 1], [here, before] = [row, was].map((one) => one && first(one.note));
      if (!was) return [];
      const after = here.top > before.top + 4 || (Math.abs(here.top - before.top) <= 4 && here.left >= before.left);
      return [!after && `第 ${row.note} 处的理由排到了第 ${was.note} 处后面`, row.at.top < was.at.bottom - 0.5 && `第 ${row.note} 处的理由压着第 ${was.note} 处的`].filter(Boolean);
    });
    if (rows.length !== notes().length) wrong.push(`${notes().length} 处画着线，理由只有 ${rows.length} 条`);
    for (const { note, head } of rows) {
      const ends = q(`.or-wires [data-note="${note}"] path`)?.getAttribute('d').match(/-?[\d.]+/g).map(Number);
      if (!ends) { wrong.push(`第 ${note} 处没有牵线`); continue; }
      const from = ends[1] + page.top, to = ends.at(-1) + page.top;
      const line = bits(note).flatMap((one) => [...one.getClientRects()]).some((at) => from >= at.top - 6 && from <= at.bottom + 6);
      if (!line) wrong.push(`第 ${note} 处的线不从那一句起`);
      if (to < head.top || to > head.bottom) wrong.push(`第 ${note} 处的线没牵到它的理由`);
    }
    return fine(wrong);
  };
  /** 亮着的是第几处：字、叶子、理由、线都得是它 */
  const lit = () => ['.or-bit', '.or-line .tp-mkb', '.or-note', '.or-wires g']
    .map((at) => [...new Set(all(`${at}[data-on]`).map((one) => one.dataset.note))].join('、') || '没有').join();
  /** 点第几处的字（一句折成两行的，点头一行） */
  const tap = async (note) => {
    const bit = bits(note)[0];
    bit.scrollIntoView({ block: 'center' });
    await frames(2);
    bit.click();
    await frames(3);
    return lit();
  };
  /** 点题目下面那排里的一片：滑到纸上那一处 */
  const jump = async (i) => {
    q('.tp-scroll').scrollTop = 0;
    await frames(2);
    all('.tp-twig button')[i].click();
    await still();
    const view = box(q('.tp-scroll')), on = q('.or-bit[data-on]').getClientRects()[0], place = (on.top - view.top) / view.height;
    return (place > 0 && place < 0.62) || `那一句停在窗口的 ${place.toFixed(2)} 处`;
  };
  /** 收起来的几截各写着什么 */
  const gaps = () => all('.or-gap').map((one) => one.textContent).join();
  /** 点开第几截收起来的：它不见了，露出来的字数和写着的一样多 */
  const unfold = async (i) => {
    const folded = all('.or-gap'), many = Number(folded[i].textContent.replace(/\D/g, ''));
    const count = () => all('.or-line').map((one) => one.textContent).join('').length, was = count();
    folded[i].click();
    await frames(4);
    const more = count() - was;
    return fine([all('.or-gap').length !== folded.length - 1 && '点了没展开', Math.abs(more - many) > many * 0.1 && `写着 ${many} 字，露出来 ${more} 字`].filter(Boolean));
  };
  /** 只剩一栏时：理由紧跟在它那一段下面 */
  const under = () => fine(all('.or-sheet .or-note').flatMap((el) => {
    const last = bits(Number(el.dataset.note)).at(-1), gap = box(el).top - box(last).bottom, near = [...el.parentElement.children];
    // 几条理由挨着的，隔着的只能是别的理由
    let before = el.previousElementSibling;
    while (before?.matches('.or-note')) before = before.previousElementSibling;
    return gap < 0 || !before?.contains(last) ? [`第 ${el.dataset.note} 处的理由不在那一段下面（隔 ${Math.round(gap)}，同一层 ${near.length} 块）`] : [];
  }));
  /** 出了页面的、左右压着的 */
  const crowded = () => {
    const page = box(q('.tp')), boxes = ['.tp-src', '.tp-art', '.or-notes'].map((at) => [at, q(at) && box(q(at))]).filter(([, at]) => at);
    const meet = boxes.flatMap(([a, p], i) => boxes.slice(i + 1).filter(([, r]) => Math.min(p.right, r.right) - Math.max(p.left, r.left) > 1
      && Math.min(p.bottom, r.bottom) - Math.max(p.top, r.top) > 1).map(([b]) => `${a} 压着 ${b}`));
    const wide = all('.or-line, .or-note, .or-gap').filter((one) => !one.closest('.or-table') && box(one).right > box(q('.tp-in')).right + 1);
    const out = boxes.filter(([, at]) => at.left < page.left - 1 || at.right > page.right + 1).map(([at]) => `${at} 出了页面`);
    return fine([...meet, ...out, wide.length && `${wide.length} 行出了页面`].filter(Boolean));
  };
  return { q, all, box, middle, frames, bits, said, leaves, reasons, lit, tap, jump, gaps, unfold, under, crowded };
})();
