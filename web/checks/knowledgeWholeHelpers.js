// 正文里几样东西写得齐全的主题页用的小工具（knowledgeWhole.sh）：点一处，看亮的是哪几个字、旁边摆的是哪一句的依据、线从哪儿牵出去。
// 之后的式子用 window.__whole 里的函数；挑得出毛病的回一句写着差在哪的话，没有就回 true。
window.__whole = (() => {
  const q = (selector, root = document) => root.querySelector(selector);
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const box = (el) => el.getBoundingClientRect();
  const near = (a, b, room = 1.5) => Math.abs(a - b) <= room;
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
  /** 垫着绿底的那几处写的什么；一句拆成两截的算一处 */
  const lit = () => {
    const spots = new Map();
    for (const el of all('.tp-art [data-on][data-claim]')) spots.set(el.dataset.spot, (spots.get(el.dataset.spot) ?? '') + el.textContent);
    return [...spots.values()].join('、');
  };
  /** 牵过去的线从哪儿起：离正文右边多远（往左是负的）、多高 */
  const start = () => {
    const [x, y] = q('.tp-thread path').getAttribute('d').match(/-?[\d.]+/g).map(Number), page = box(q('.tp-in'));
    return { x: x + page.left - box(q('.tp-art')).right, y: y + page.top };
  };
  /**
   * 点一处。lights 是该亮的字，mark 是依据栏写的标记，line 是线该从哪儿起：row 整行垫着底色的右边、edge 正文的右边、word 紧跟着那几个字；
   * at 是线该对着哪一处（不写就是点的这一处）
   */
  const tap = async (el, { lights, mark, line, at = el }) => {
    el.scrollIntoView({ block: 'center' });
    await frames(2);
    el.click();
    await frames(3);
    const { x, y } = start(), on = box(at), wrong = [];
    if (lit() !== lights) wrong.push(`亮的是「${lit()}」`);
    if (q('.tp-proof header b')?.textContent !== mark) wrong.push(`依据写着「${q('.tp-proof header b')?.textContent}」`);
    if (y < on.top || y > on.bottom) wrong.push(`线在 ${Math.round(y)} 高，点的那处在 ${Math.round(on.top)} 到 ${Math.round(on.bottom)}`);
    if (line === 'row' ? !near(x, 14) : line === 'edge' ? !near(x, 6) : x > -20) wrong.push(`线从正文右边 ${Math.round(x)} 起`);
    return wrong.length ? wrong.join('；') : true;
  };
  /** 横条占满的几成（取整）；榜上的横条照第一条比 */
  const bars = () => all('.tp-meter i').map((one) => Math.round((box(one).width / box(one.parentElement).width) * 100)).join();
  const ranks = () => {
    const wide = all('.tp-track i').map((one) => box(one).width);
    return wide.map((one) => Math.round((one / wide[0]) * 100)).join();
  };
  /** 题目下面那排叶子：一片占多宽（有几种写几种）、排成几行 */
  const twig = () => {
    const wide = new Set(all('.tp-twig button').map((one) => box(one).width));
    const rows = new Set(all('.tp-twig > div').map((one) => Math.round(box(one).bottom)));
    return `${[...wide].join('、')} 宽，${rows.size} 行`;
  };
  /** 点题目下面那排里第几片：滑到那一句，依据和线对着它 */
  const jump = async (i) => {
    q('.tp-scroll').scrollTop = 0;
    await frames(2);
    all('.tp-twig button')[i].click();
    await still();
    const view = box(q('.tp-scroll')), on = box(q('.tp-art [data-on][data-claim]')), proof = box(q('.tp-proof'));
    const place = (on.top - view.top) / view.height;
    if (place < 0 || place > 0.62) return `那一句停在窗口的 ${place.toFixed(2)} 处`;
    if (proof.top < view.top || !near(proof.top, on.top, 40)) return `依据在 ${Math.round(proof.top)}，那一句在 ${Math.round(on.top)}`;
    return near(start().y, on.top + on.height / 2, 8) || `线在 ${Math.round(start().y)} 高`;
  };
  /** 目录里亮的是不是这一节 */
  const current = (one) => {
    const now = q('.tp-toc [aria-current]')?.textContent;
    return now === one.textContent || `亮的是「${now}」`;
  };
  /** 点目录里第几行：节题停在顶上，亮的就是它；最后几节够不到顶也亮它 */
  const go = async (i) => {
    const row = all('.tp-toc button').at(i);
    row.click();
    await still();
    const view = q('.tp-scroll'), head = all('.tp-art h2').find((one) => one.textContent === row.textContent);
    const top = box(head).top - box(view).top, end = view.scrollTop + view.clientHeight >= view.scrollHeight - 2;
    if (!end && !near(top, 104, 2)) return `「${row.textContent}」停在 ${Math.round(top)}`;
    return current(row);
  };
  /** 自己滚：第几节的节题刚过顶上那条线 */
  const roll = async (i) => {
    const view = q('.tp-scroll'), head = all('.tp-art h2').at(i);
    view.dispatchEvent(new WheelEvent('wheel', { deltaY: 1 }));
    view.scrollTop += box(head).top - box(view).top - 60;
    await still();
    return current(head);
  };
  /** 窄窗口里点一处：依据是不是紧跟在它那张表、那一件、那块代码下面 */
  const under = async (at) => {
    const el = q(at);
    el.scrollIntoView({ block: 'center' });
    el.click();
    await frames(3);
    return q('.tp-proof').previousElementSibling === el.closest('.tp-table, .tp-clash, .tp-code');
  };
  /** 能复制的几段：字不钻到叶子和「复制」底下，开关、文件名不从中间断开，按钮和头一行齐 */
  const codes = () => all('.tp-code').flatMap((one, i) => {
    const text = document.createRange(), middle = (at) => (at.top + at.bottom) / 2, button = box(q('.button', one));
    text.selectNodeContents(q('pre', one));
    const lines = [...text.getClientRects()].filter((line) => line.width > 0), free = box(q(':scope > span', one)).left;
    return [
      lines.some((line) => line.right > free && middle(line) < button.bottom) && '有字压在「复制」底下',
      all('pre span', one).some((part) => part.getClientRects().length > 1) && '有个开关从中间断开了',
      !near(middle(lines[0]), middle(button), 1) && `按钮比头一行低 ${middle(button) - middle(lines[0])}`,
    ].filter(Boolean).map((wrong) => `第 ${i + 1} 段${wrong}`);
  }).join('；') || true;
  /** 一行来源的名字写得很长：名字截断，日子还是整个的一行 */
  const longName = (at) => {
    const name = q(`${at} > span:not(.icon)`), day = q(`${at} time`), was = name.firstChild.data, tall = box(day).height;
    name.firstChild.data = '名字很长的一处来源'.repeat(6);
    const same = near(box(day).height, tall, 0.5) && box(day).right <= box(q('.tp-proof')).right + 1;
    name.firstChild.data = was;
    return same;
  };
  /** 要点换成这几句大字：排成几格一行、最多占几行；一格一行的，小字对不对得齐。折了行的点中它，每一行的字都还在（没被裁掉） */
  const bigs = async (...words) => {
    const cells = all('.tp-cells .tp-cell'), held = cells.map((one) => q('.tp-held', one)), was = held.map((one) => one.firstChild.data);
    const write = async (says, width) => {
      says.forEach((say, i) => { held[i].firstChild.data = say; });
      q('.tp-art').style.width = width; // 宽窄一变就重新量
      await frames(4);
    };
    await write(words, '539px');
    const each = new Set(cells.map((one) => box(one).left)).size, lines = held.map((one) => one.getClientRects().length), tall = Math.max(...lines);
    const long = held[lines.indexOf(tall)];
    long.click();
    await frames(3);
    const gone = [...long.getClientRects()].some((at) => document.elementFromPoint(at.left + at.width / 2, at.top + at.height / 2) !== long);
    const even = new Set(cells.map((one) => box(q(':scope > span', one)).left)).size === 1;
    await write(was, '');
    return `一行 ${each} 格，字占 ${tall} 行${gone ? '，有一行不见了' : ''}${each === 1 ? (even ? '，对齐' : '，小字没对齐') : ''}`;
  };
  return { q, all, box, near, frames, tap, bars, ranks, twig, jump, go, roll, under, codes, longName, bigs };
})();
