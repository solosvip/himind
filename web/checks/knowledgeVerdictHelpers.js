// 开头写了结论的主题页用的小工具（knowledgeVerdict.sh），点一处、量一处接着用 knowledgeWholeHelpers.js 的。
// 之后的式子用 window.__verdict 里的函数；挑得出毛病的回一句写着差在哪的话，没有就回 true。
window.__verdict = (() => {
  const { q, all, box, near, frames } = window.__whole;
  const bare = (el) => {
    const copy = el.cloneNode(true);
    all('.tp-mkb, .tp-many', copy).forEach((one) => one.remove());
    return copy.textContent.replace(/\u2060/g, '').trim();
  };
  const middle = (at) => at.top + at.height / 2;
  /** 几样东西从上到下的先后 */
  const order = () => Object.entries({ 结论: '.tp-choices', 误解: '.tp-myths', 待补充: '.tp-gaps', 叶子: '.tp-twig', 详细内容: '.tp-rest' })
    .map(([name, at]) => [name, box(q(at)).top]).sort((a, b) => a[1] - b[1]).map(([name]) => name).join('、');
  const choice = (i) => {
    const row = all('.tp-choices > li')[i];
    return [all('.tp-when > span', row).map((one) => one.textContent).join('/'), bare(q('.tp-take b', row)), q('.tp-take > span', row).textContent].join('｜');
  };
  const lined = () => {
    const lefts = new Set(['.tp-take', '.tp-myths li > span', '.tp-fold h2 small'].flatMap((at) => all(at).map((one) => box(one).left.toFixed(1))));
    return lefts.size === 1 || [...lefts].join('、');
  };
  const strings = () => {
    const wrong = all('.tp-choices > li').flatMap((row, i) => {
      const line = box(q('.tp-when i', row)), word = box(q('.tp-when > span > span', row)), pick = q('.tp-held', row).getClientRects()[0];
      return [
        line.width < 12 && '线太短', line.left < word.right && '线压着情况', line.right > box(q('.tp-take', row)).left && '线压着选择',
        !near(middle(line), middle(pick), 1.5) && `线在 ${middle(line).toFixed(1)}，字的正中在 ${middle(pick).toFixed(1)}`,
      ].filter(Boolean).map((said) => `第 ${i + 1} 条${said}`);
    });
    const ends = new Set(all('.tp-choices .tp-when i').map((one) => box(one).right.toFixed(1)));
    if (ends.size > 1) wrong.push(`点不在一条竖线上：${[...ends].join('、')}`);
    return wrong.length === 0 || wrong.join('；');
  };
  /** 出处的名字太长：标记和出处各占一行，前头没有「·」（剪在左边界外面）；名字截断，日子写全 */
  const longName = () => {
    const small = q('.tp-basis small'), [mark, who] = all(':scope > span', small), one = q('.tp-who', who), name = q('span', one);
    const left = (el) => el.getBoundingClientRect().left, start = left(q('.tp-basis button > span:last-child'));
    const cut = getComputedStyle(small).clipPath, dotEnd = left(who) + parseFloat(cut.split(' ').at(-1)), day = document.createRange();
    day.selectNodeContents(one.lastChild);
    return [
      box(who).top <= box(mark).top && '没换行', !near(left(one), start, 0.6) && '换行以后没对齐',
      (!cut.startsWith('inset(') || dotEnd > start + 0.6) && '「·」露着', name.scrollWidth <= name.clientWidth && '名字没截',
      day.getBoundingClientRect().right > box(small).right + 0.6 && '日子被截了', !/ · .*\d+月\d+日$/.test(one.textContent) && one.textContent,
    ].filter(Boolean).join('、') || true;
  };
  const headed = (at) => q(`${at} header`)?.textContent.replace('综合', '综合 ');
  /** 旁边列的：由几句得来，那几句各是什么 */
  const panel = () => [headed('.tp-proof'), ...all('.tp-basis button > span:last-child > span').map((one) => one.textContent)].join('｜');
  /** 几句下面的小灰字：一个人一截，每截在一行里；原文没写日子的写着哪天存的 */
  const people = () => {
    const each = all('.tp-basis .tp-who'), said = each.map((one) => one.textContent.replace('，', ''));
    if (each.some((one) => one.getClientRects().length > 1 || one.scrollWidth > one.clientWidth + 1)) return '有个人拆成了两行，或者截断了';
    return (said.some((one) => / · \d+月\d+日$/.test(one)) && said.some((one) => / · 存于 \d+月\d+日$/.test(one))) || said.join('；');
  };
  const picked = () => all('.tp-choices > li[data-on] .tp-held').map(bare).join('、') || '一条都没亮';
  const proof = () => [q('.tp-proof .tp-why')?.textContent, q('.tp-proof header b')?.textContent, picked()].join('｜');
  const click = async (el) => {
    el.click();
    await frames(3);
  };
  /** 点旁边那几句里的第几句：先写着哪句话、是什么标记，页上哪一条还亮着 */
  const into = async (i) => {
    await click(all('.tp-basis button')[i]);
    return q('.tp-to-basis') ? proof() : '没有回去的路';
  };
  const back = async () => {
    await click(q('.tp-to-basis'));
    return panel();
  };
  const leaf = async (row, i) => {
    await click(all('.tp-mkb', all('.tp-choices > li')[row])[i]);
    return q('.tp-to-basis') ? proof() : '没有回去的路';
  };

  // 下面收着的各节
  const nameOf = (fold) => q('h2 span', fold).textContent;
  const fold = (name) => all('.tp-fold').find((one) => nameOf(one) === name);
  /** 正文写的几节，不算相关主题、更新记录 */
  const written = () => all('.tp-sec > .tp-fold');
  const rows = () => written().map((one) => `${nameOf(one)}：${q('small', one).textContent}`).join('；');
  const opened = () => all('.tp-fold').filter((one) => q('h2 button', one).getAttribute('aria-expanded') === 'true').map(nameOf).join('、');
  const settled = () => window.__steps.calm();
  const toggle = async (name) => {
    const head = q('h2 button', fold(name)), was = box(head).top;
    head.click();
    await settled();
    return near(box(head).top, was) ? opened() : `那一行挪了 ${Math.round(box(head).top - was)}`;
  };
  const byKey = async (name) => {
    const head = q('h2 button', fold(name));
    head.focus();
    if (document.activeElement !== head) return '按键走不到';
    head.click();
    await settled();
    return opened();
  };
  const pairs = (name) => all('.tp-pairs li > b', fold(name)).map((one) => one.textContent).join('、');
  /** 名字后面那一句，展开以后正文里又写了一遍 */
  const twice = (name) => {
    const line = q('small', fold(name)).textContent;
    return all('.tp-part', fold(name)).some((one) => one.textContent.includes(line));
  };
  const bylines = (name) => all('.tp-pairs li', fold(name)).map((row) => (all('.tp-who', row).length ? `${all('.tp-who', row).length} 个人` : '不写')).join('、');
  /** 左边那束线在画布上，看不到它画在哪；数它量的那几处：每一节都量得到、都在自己头一行上 */
  const sprouts = () => {
    const canvas = q('.tp-vine'), page = box(q('.tp-in')), pen = canvas.getContext('2d'), scale = canvas.width / box(canvas).width;
    const wrong = all('.tp-sec[data-facet]').flatMap((one) => {
      const head = q('h2 button > span, .tp-label, .tp-take > b', one), at = box(head);
      const y = at.top + Math.min(at.height, parseFloat(getComputedStyle(head).lineHeight)) / 2;
      const x = box(q('.tp-art')).left - box(canvas).left - 12, top = y - box(canvas).top;
      const { data } = pen.getImageData(Math.round((x - 14) * scale), Math.round((top - 9) * scale), Math.round(26 * scale), Math.round(18 * scale));
      return data.some((value, i) => i % 4 === 3 && value > 60) ? [] : [head.textContent.slice(0, 6)];
    });
    return wrong.length === 0 || `${wrong.join('、')} 旁边没有叶子（纸高 ${Math.round(page.height)}）`;
  };
  /** 点一下「全部展开」、再点一下；only 是只展开 */
  const everything = async (only) => {
    const button = q('.tp-rest button'), said = [];
    for (let i = 0; i < (only ? 1 : 2); i++) {
      button.click();
      await settled();
      said.push(`${button.textContent} ${written().filter((one) => q('h2 button', one).getAttribute('aria-expanded') === 'true').length}`);
    }
    return said.join('，');
  };
  const leave = () => q('.list-pane .tb button[aria-label^=返回]').click();

  const under = async (i) => {
    all('.tp-choices > li:not(.tp-under)')[i].click();
    await frames(3);
    const at = [...q('.tp-choices').children].findIndex((one) => one.classList.contains('tp-under'));
    return `第 ${at} 条下面：${headed('.tp-under')}`;
  };
  const narrow = () => {
    const art = q('.tp-art'), row = q('.tp-choices > li'), out = all('.tp-art *').filter((one) => box(one).right > box(art).right + 1 && !one.closest('pre'));
    if (box(q('.tp-take', row)).top < box(q('.tp-when', row)).bottom - 1) return '情况和选择还并排挤着';
    return out.length === 0 || `顶出去的：${out.slice(0, 3).map((one) => `${one.className || one.tagName}「${one.textContent.slice(0, 10)}」`).join('、')}`;
  };
  const come = () => `${all('.tp-choices > li').length} 条结论，${all('.tp-myths li').length} 条误解，收着 ${written().length} 节`;
  return {
    order, choice, lined, strings, longName, panel, people, into, back, leaf, under, narrow, come,
    section: fold, rows, opened, toggle, byKey, pairs, twice, bylines, sprouts, everything, leave,
  };
})();
