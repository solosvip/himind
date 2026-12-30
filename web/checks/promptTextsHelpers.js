// 文字那一类的检查用的小工具（promptTexts.sh）：接在 promptWallHelpers.js 后面，添到 window.__pp 上。
// 编的十四条照 textSamples.ts 的先后从 0 数：0 把长信改短（一处能改）、1 外婆也会用的说明、2 读书会的十个问题、3 只带一个包的清单（JSON）、
// 5 小镇一百年（一万多字）、6 录音里的菜谱（没写它做什么）。三十条的时候多出来的照着再排一轮，题目后面写「（2）」
Object.assign(window.__pp, (() => {
  const P = window.__pp, S = window.__shell, F = window.__fakeShell, { box } = P;
  const id = (n) => 400000 - n;
  const sample = (n) => P.list().find((one) => one.id === id(n));
  const rename = (n, more) => F.prompts.change([id(n)], (was) => was.map((one) => (one.id === id(n) ? { ...one, ...more } : one)));
  const promptOf = (el) => P.list().find((one) => one.id === Number(el?.dataset.prompt));
  const round = (b) => [b.x, b.y, b.w, b.h].map(Math.round);

  // —— 墙上：画着的一格格，照眼睛看的先后（一排排、从左到右）；第 n 条在哪一格
  const notes = () => S.$$('.prompt-wall [data-cell] > .prompt-note').map((el) => ({ el, b: box(el) }))
    .sort((a, c) => Math.round(a.b.y - c.b.y) || a.b.x - c.b.x).map((one) => one.el);
  const note = (n) => S.$(`.prompt-wall .prompt-note[data-prompt="${id(n)}"]`);
  const titles = () => notes().map((one) => one.querySelector('h3').textContent);
  // 露着的那几行
  const peek = (el) => el.querySelector('.prompt-peek');
  const tap = (n) => note(n).querySelector('h3 > button').click();
  // 一排排有没有对齐：左右顶到边、同一排的细线在一条直线上、一样宽；露着的字没伸到下一排、没被切掉半行；回一排放几条
  const columns = () => {
    const wall = box(S.$('.prompt-wall')), gap = S.px('--prompt-note-gap'), rows = new Map(), wrong = [];
    for (const one of notes()) {
      const y = Math.round(box(one).y);
      rows.set(y, [...(rows.get(y) ?? []), one]);
    }
    const all = [...rows.values()], wide = all.flat().map((one) => box(one).w), most = Math.round((wall.w + gap) / (wide[0] + gap));
    if (all.some((row) => Math.abs(box(row[0]).x - wall.x) > 0.5)) wrong.push('左边没对齐');
    if (all.some((row) => row.length === most && Math.abs(box(row.at(-1)).right - wall.right) > 0.5)) wrong.push('右边没顶到');
    if (Math.max(...wide) - Math.min(...wide) > 1.5) wrong.push(`宽窄不一 ${Math.min(...wide)}～${Math.max(...wide)}`);
    for (const one of all.flat()) {
      const its = peek(one), line = parseFloat(getComputedStyle(its).lineHeight), whole = its.clientHeight / line;
      if (box(its).bottom > box(one).bottom + 0.5) wrong.push(`伸出来了 ${one.textContent.slice(0, 8)}`);
      if (whole > 6.01 || Math.abs(whole - Math.round(whole)) > 0.05) wrong.push(`切了半行 ${whole} ${one.textContent.slice(0, 8)}`);
    }
    return wrong.length ? wrong.slice(0, 4).join() : most;
  };
  // 一组里从高到低（一条有几行）；没露完的写着多少字，露完的不写
  const falls = (label) => {
    const heads = S.$$('.prompt-shelf').map((one) => ({ name: one.textContent, y: box(one).y })).sort((a, b) => a.y - b.y);
    const at = heads.findIndex((one) => one.name.startsWith(label));
    const its = notes().filter((one) => box(one).y > heads[at].y && box(one).y < (heads[at + 1]?.y ?? Infinity)).map((one) => peek(one).clientHeight);
    return (its.length > 2 && its.every((high, n) => n === 0 || high <= its[n - 1])) || its.join();
  };
  const sized = () => {
    const wrong = notes().filter((one) => (peek(one).scrollHeight > peek(one).clientHeight + 1) !== !!one.querySelector('.prompt-note-size'));
    return wrong.length === 0 || wrong.map((one) => one.textContent.slice(0, 12)).join();
  };

  // —— 复制：哪一格露着「复制」、哪一格写着「已复制」；鼠标往哪放
  const copyOf = (el) => el.querySelector('.prompt-note-copy');
  const ready = () => notes().filter((one) => getComputedStyle(copyOf(one)).opacity === '1').map((one) => promptOf(one).title).join();
  const saying = () => notes().filter((one) => copyOf(one).textContent === '已复制').map((one) => promptOf(one).title).join();
  const middleOf = (el) => { const b = box(el); return `${Math.round(b.x + b.w / 2)} ${Math.round(b.y + b.h / 2)}`; };
  const at = (n) => middleOf(peek(note(n)));
  const atCopy = (n) => middleOf(copyOf(note(n)));

  // —— 展开的那块：读着哪条。墙上只有它是展开着的，那块写的、全文也是它；回它的题目
  const part = (selector) => P.inside(selector);
  const reading = () => {
    const on = S.$$(".prompt-wall [data-out=''] > .prompt-note"), one = promptOf(on[0]);
    const same = on.length === 1 && one && P.title() === one.title && [one.text, one.chinese?.text].includes(part('.prompt-text')?.textContent);
    return same ? one.title : JSON.stringify([on.length, one?.title, P.title()]);
  };
  const coded = () => {
    const text = part('.prompt-text'), { whiteSpace, fontFamily } = getComputedStyle(text), kept = text.textContent.includes('\n    "weather');
    return ('code' in text.dataset && kept && whiteSpace.startsWith('pre') && /mono/i.test(fontFamily)) || JSON.stringify([kept, whiteSpace, fontFamily]);
  };
  // 一行字的底线在哪；左边题目和右边全文头一行的底线齐，「收起」和题目那一行的正中齐。GitHub 那边没有苹方，换成别的字体要差 1
  const baseline = (el) => {
    const mark = document.createElement('span');
    mark.style.display = 'inline-block';
    el.prepend(mark);
    const { bottom } = mark.getBoundingClientRect();
    mark.remove();
    return bottom;
  };
  const mid = (b) => b.y + b.h / 2;
  const level = () => {
    const [title, words, close] = [baseline(part('h2')), baseline(part('.prompt-text')), mid(box(P.act('收起')))];
    const line = box(part('h2')).y + parseFloat(getComputedStyle(part('h2')).lineHeight) / 2;
    const [side, text] = ['.prompt-side', '.prompt-text'].map((one) => box(part(one))), beside = side.right <= text.x;
    return ((beside ? Math.abs(title - words) < 1.6 : side.bottom <= text.y) && Math.abs(close - line) < 1.1) || JSON.stringify([title, words, close, line]);
  };
  // 往下读长的一条：左边那一栏、「收起」停在工具栏下面
  const stuck = () => {
    const [side, close] = [box(part('.prompt-side')), box(P.act('收起'))].map((b) => Math.round(b.y));
    return (side > 70 && side < 130 && close === side && box(P.panel()).y < 0) || JSON.stringify([side, close]);
  };
  // 哪儿都没伸到外面、谁也不压着谁
  const apart = () => {
    const page = P.area(), all = ['.prompt-side', '.prompt-text'].map((one) => box(part(one))), its = box(P.panel()), pane = box(S.$('.prompt-pane'));
    const [side, text] = all, over = side.right > text.x && side.bottom > text.y;
    const within = all.every((b) => b.x >= its.x && b.right <= its.right) && its.x >= pane.x && its.right <= pane.right;
    return (!over && within && page.scrollWidth <= page.clientWidth)
      || JSON.stringify([its, side, text, page.scrollWidth, page.clientWidth].map((one) => (one.w ? round(one) : one)));
  };

  const marks = (el) => (el ? [...el.querySelectorAll('mark')].map((one) => one.textContent).join() : '');
  // 全文里头一处搜到的，在眼前露着的那一块里
  const hitShown = () => {
    const b = box(part('.prompt-text mark'));
    return (b.y > 70 && b.bottom < innerHeight) || JSON.stringify(b);
  };
  // 一条光有字的收藏
  const plain = () => F.items.find((one) => !one.media?.length && !one.video && !one.note && !one.needs_completion).id;
  return {
    sample, rename, notes, note, titles, peek, tap, columns, falls, sized, ready, saying, at, atCopy,
    part, reading, coded, level, stuck, apart, marks, hitShown, plain,
  };
})());
