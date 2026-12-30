// 一行一件事的主题页用的小工具（knowledgeRows.sh），点一处、量一处接着用 knowledgeWholeHelpers.js 的，收放、走一步用 knowledgeVerdictHelpers.js、knowledgeStepsHelpers.js 的。
// 之后的式子用 window.__rows 里的函数；挑得出毛病的回一句写着差在哪的话，没有就回 true。
window.__rows = (() => {
  const { q, all, box, near } = window.__whole;
  const settled = () => window.__steps.calm();
  const text = (el) => el?.textContent.replace(/\s+/g, ' ').trim() ?? '';
  /** 题目下面几行 */
  const fact = (one) => `${text(q('dt', one))}：${[...q('dd', one).children].map(text).join('、')}`;
  const under = () => [text(q('.tp-aka')), ...all('.tp-facts > div').map(fact)].join('｜');
  const section = (name) => all('.tp-sec').find((one) => text(q('h2 span, h2', one)).startsWith(name));
  const lines = (name) => all('.tp-rows > li:not(.tp-under)', section(name));
  /** 一行：小名字、那句话、只在什么时候算数、说不准 */
  const said = (li) => all(':scope > span .tp-say', li).map((one) => one.textContent).join('').replace(/\u2060/g, '').trim();
  const line = (li) => [text(q('b', li)), said(li), text(q('.tp-cond', li)), text(q('.tp-doubt', li))].filter(Boolean).join('／');
  const rows = (name) => lines(name).map(line).join('；');
  /** 左右两栏：题目下面的、结论、误解、收着的各节、一行行、时间线，右半边都从同一条竖线起；没有小名字的从最左边起 */
  const lined = () => {
    const right = ['.tp-facts dd', '.tp-take', '.tp-myths li > span', '.tp-fold h2 small', '.tp-rows > li:not([data-bare]) > span', '.tp-time li > div'];
    const lefts = new Set(right.flatMap((at) => all(at).map((one) => box(one).left.toFixed(1)))), edge = box(q('.tp-art')).left;
    const names = [...all('.tp-rows > li[data-bare] > span'), ...all('.tp-rows > li > b'), ...all('.tp-time time')].filter((one) => !near(box(one).left, edge));
    if (names.length) return `没从最左边起：${names.slice(0, 3).map(text).join('、')}`;
    return lefts.size === 1 || [...lefts].join('、');
  };
  /** 时间线：日子旁边一天一个点，点都在日子右边、不压着字 */
  const dots = () => {
    const wrong = all('.tp-time time').filter((one) => {
      const words = document.createRange();
      words.selectNodeContents(one);
      const dot = getComputedStyle(one, '::before');
      return words.getBoundingClientRect().right > box(one).right - parseFloat(dot.right) - parseFloat(dot.width);
    });
    return wrong.length === 0 || `点压着 ${wrong.map(text).join('、')}`;
  };
  /** 时间线上「谁说的」单独成一行的，从那句话的左边起；一个折下来的都没有就没查着 */
  const hung = () => {
    const under = all('.tp-time li').map((one) => [q('.tp-event', one), q('.tp-by', one)]).filter(([, who]) => who)
      .map(([say, who]) => [box(say), who.getClientRects()[0], text(who)]).filter(([say, who]) => who.top > say.bottom - 6);
    if (!under.length) return '没有折下来的';
    const off = under.filter(([say, who]) => !near(say.left, who.left));
    return off.length === 0 || off.map(([say, who, name]) => `${name} 差 ${who.left - say.left}`).join('、');
  };
  /** 时间线上折成几行的一句，「谁说的」跟在最后一行后面；那一行真放不下的才另起一行 */
  const trails = () => {
    const many = all('.tp-time li').map((one) => [q('.tp-event', one), q('.tp-by', one)]).filter(([say, who]) => who && say.getClientRects().length > 1);
    if (!many.length) return '没有折行的一句';
    const off = many.filter(([say, who]) => {
      const last = [...say.getClientRects()].at(-1), by = who.getClientRects()[0], room = box(say.closest('p')).right - last.right;
      return Math.abs(last.bottom - by.bottom) > 8 && box(who).width + 12 < room;
    });
    return off.length === 0 || `另起了一行：${off.map(([, who]) => text(who)).join('、')}`;
  };
  const time = () => all('.tp-time > li').map((one) => [text(q('.tp-event', one)), ...all('s', one).map(text)].join(' ← ')).join('；');
  const act = (word, root = document) => all('.tp-row-act', root).find((one) => text(one).startsWith(word));
  /** 点「改过」「已划掉几句」：开着的时候列着哪几句，收着是空的 */
  const toggle = async (word, name) => {
    const button = act(word, section(name));
    button.click();
    await settled();
    return all('.tp-old', button.closest('.tp-gone, li')).map((one) => `${text(q('s', one))}｜${text(q('small > span', one))}`).join('；');
  };
  const red = () => all('.tp-doubt b').every((one) => getComputedStyle(one).color !== getComputedStyle(one.parentElement).color);
  /** 依据栏里一组一组的小标题，和「原来」「也在这几页」下面列的 */
  const proof = () => [...all('.tp-proof h4').map(text), ...all('.tp-proof .tp-old s').map(text), ...all('.tp-proof .tp-links button').map(text)].join('、');
  const pick = async (words) => {
    q('.tp-say', all('.tp-rows > li').find((li) => said(li).startsWith(words))).click();
    await settled();
    return proof();
  };
  /** 看得见：整个在窗口里，不被底下的框挡着 */
  const inView = (el) => el && box(el).top >= 0 && box(el).bottom < innerHeight - 90;
  const toTime = async () => {
    q('.tp-facts button').click();
    await settled();
    return (inView(q('.tp-time li')) && text(q('.tp-time li .tp-event'))) || '时间线不在眼前';
  };
  /** 点时间线上第几条：滑到正文里那一行，点中它 */
  const event = async (i) => {
    all('.tp-time .tp-event')[i].click();
    await settled();
    const on = all('.tp-rows [data-on][data-claim]');
    return (inView(on[0]) && all('.tp-rows > li').filter((li) => q('[data-on][data-claim]', li)).map(line).join('；')) || '那一行不在眼前';
  };
  /** 垫着底色的几句，头一截的左边、末一截的右边都是圆角 */
  const round = () => {
    const lit = all('.tp-rows .tp-say:is([data-on], [data-fresh=new])').filter((one) => box(one).width), at = Map.groupBy(lit, (one) => one.dataset.spot);
    const wrong = [...at.values()].filter((parts) => {
      const [head, tail] = [parts[0], parts.at(-1)].map((one) => getComputedStyle(one));
      return !parseFloat(head.borderTopLeftRadius) || !parseFloat(tail.borderTopRightRadius);
    });
    return (at.size > 0 && wrong.length === 0) || `角是直的：${wrong.map((parts) => parts.map(text).join('')).join('、')}`;
  };
  const box1 = () => q('.tp-proof .tp-editor textarea');
  /** 窄到一栏：依据就在点中的那一行里面，占满整行 */
  const tucked = async (words) => {
    await pick(words);
    const at = q('.tp-under'), li = at?.closest('li');
    if (!li) return '依据不在行里';
    return near(box(at).left, box(li).left) && near(box(at).right, box(li).right) ? line(li) : '依据没占满一整行';
  };
  const out = () => {
    const edge = box(q('.tp-art')).right + 1, inside = all(':is(.tp-facts, .tp-rows, .tp-gone, .tp-time) *');
    const over = inside.filter((one) => box(one).width && box(one).right > edge);
    return over.length === 0 || `顶出去的：${over.slice(0, 3).map((one) => `${one.className || one.tagName}「${text(one).slice(0, 10)}」`).join('、')}`;
  };
  /** 正文各段写着的字 */
  const body = () => all('.tp-part').map((one) => one.textContent).join('⏎');
  return { q, all, text, body, under, rows, lined, dots, time, toggle, red, proof, pick, toTime, event, box1, tucked, out, act, round, hung, trails };
})();
