// 文字那一类的检查用的小工具（promptTexts.sh）：接在 promptWallHelpers.js 后面，添到 window.__pp 上。
// 编的十四条照 textSamples.ts 的先后从 0 数：0 把长信改短（一处能改）、1 外婆也会用的说明、2 读书会的十个问题、3 只带一个包的清单（JSON）、
// 5 小镇一百年（一万多字）、6 录音里的菜谱（没写它做什么）。三十条的时候多出来的照着再排一轮，题目后面写「（2）」
Object.assign(window.__pp, (() => {
  const P = window.__pp, S = window.__shell, F = window.__fakeShell, { box } = P;
  const wait = (ms) => new Promise((done) => setTimeout(done, ms));
  const id = (n) => 400000 - n;
  const sample = (n) => P.list().find((one) => one.id === id(n));
  const rename = (n, more) => F.prompts.change([id(n)], (was) => was.map((one) => (one.id === id(n) ? { ...one, ...more } : one)));
  const promptOf = (el) => P.list().find((one) => one.id === Number(el?.dataset.prompt));
  const names = () => S.$$('.prompt-name[data-prompt]');
  const name = (n) => S.$(`.prompt-name[data-prompt="${id(n)}"]`);
  const heads = () => S.$$('.prompt-names-shelf').map((one) => one.textContent);
  const part = (selector) => S.$(`.prompt-read ${selector}`);
  const tap = (label) => S.$$('.prompt-read button').find((one) => one.textContent.startsWith(label)).click();

  // 正读着哪条：左边只有它是黑的，右边写的、全文也是它
  const reading = () => {
    const on = S.$$('.prompt-name[data-on]'), one = promptOf(on[0]), said = S.$('.prompt-read')?.getAttribute('aria-label');
    const same = on.length === 1 && one && said === one.title && part('.prompt-text').textContent === one.text;
    return same ? one.title : JSON.stringify([on.length, one?.title, said]);
  };
  // 哪条题目后面写着「已复制」
  const saying = () => S.$$('.prompt-name').filter((one) => one.textContent.endsWith('已复制')).map((one) => promptOf(one).title).join();
  const coded = () => {
    const text = part('.prompt-text'), { whiteSpace, fontFamily } = getComputedStyle(text), kept = text.textContent.includes('\n    "weather');
    return ('code' in text.dataset && kept && whiteSpace.startsWith('pre') && /mono/i.test(fontFamily)) || JSON.stringify([kept, whiteSpace, fontFamily]);
  };

  // 一行字的底线在哪；头一个题目和右边那句大字的齐不齐。GitHub 那边没有苹方，换成别的字体要差 1
  const baseline = (el) => {
    const mark = document.createElement('span');
    mark.style.display = 'inline-block';
    el.prepend(mark);
    const { bottom } = mark.getBoundingClientRect();
    mark.remove();
    return bottom;
  };
  const level = () => {
    const [left, right] = [baseline(names()[0].firstElementChild), baseline(part('.prompt-lead'))];
    return Math.abs(left - right) < 1.1 || JSON.stringify([left, right]);
  };

  // 「复制」那颗：图标画着，图标和字合起来在按钮正中。图标两边本来就空一点，差几个像素的不算
  const middle = () => {
    const [frame, icon, word] = [part('.prompt-copy'), part('.prompt-copy .icon'), part('.prompt-copy > span:last-child')].map(box);
    const [left, right] = [icon.x - frame.x, frame.right - word.right];
    return (icon.w > 8 && Math.abs(left - right) < 8) || JSON.stringify([icon.w, left, right]);
  };

  // 鼠标放哪：第几条题目上
  const at = (n) => { const b = box(name(n)); return `${Math.round(b.x + 40)} ${Math.round(b.y + b.h / 2)}`; };

  // 在页面里动鼠标：一条条指过去的、一步不停擦过去的，外面一下下动太慢
  const steer = (x, y) => document.elementFromPoint(x, y).dispatchEvent(new PointerEvent('pointermove', { bubbles: true, clientX: x, clientY: y }));
  // 指着一条题目，等右边换成它；页面还在动时指的不算，隔一会儿再动一下，最多 6 秒
  const readOne = async (el) => {
    const want = promptOf(el).title;
    for (let k = 0; k < 120 && reading() !== want; k++) {
      const b = box(el);
      steer(b.x + 30, Math.round(b.y + b.h / 2) + (k % 2));
      await wait(50);
    }
    return reading() === want ? want : `没读到 ${want}`;
  };
  const read = (n) => readOne(name(n));
  // 从上到下指一遍露着的：每条都读得到，出处、按钮、全文各在原处
  const walk = async () => {
    const places = new Map();
    for (const one of names().filter((each) => box(each).bottom < innerHeight - 4)) {
      const got = await readOne(one), spots = ['.prompt-meta', '.prompt-acts', '.prompt-box'].map((each) => Math.round(box(part(each)).y * 10) / 10).join();
      places.set(spots, [...(places.get(spots) ?? []), got]);
    }
    const all = [...places.values()].flat();
    return (places.size === 1 && all.length > 5 && !all.some((one) => one.startsWith('没读到'))) || [...places];
  };
  // 从这条题目斜着往右边那一栏走，一步不停：擦过底下几条
  const slip = (el) => {
    const b = box(el), passed = new Set();
    for (let k = 0; k < 8; k++) {
      const [x, y] = [b.x + 30 + k * 30, b.y + b.h / 2 + k * 14];
      steer(x, y);
      passed.add(promptOf(document.elementFromPoint(x, y).closest('.prompt-name'))?.title);
    }
    S.$('.prompt-names').dispatchEvent(new PointerEvent('pointerout', { bubbles: true, relatedTarget: S.$('.prompt-read') }));
    return passed.size;
  };

  // 去了侧栏的一组：标题停在工具栏下面，侧栏、工具栏写的是它，读它的头一条
  const scopeOf = (label) => P.rail().find((one) => P.row(one).textContent.startsWith(label));
  const landed = (label) => {
    const head = S.$$('.prompt-names-shelf').find((one) => one.textContent.startsWith(label)), top = Math.round(box(head).y);
    const first = promptOf(head.parentElement.querySelector('.prompt-name')).title, lit = P.lit(), said = S.$('.prompt-where')?.textContent;
    return (top > 70 && top < 130 && lit === scopeOf(label) && said === label && reading() === first) || JSON.stringify([top, lit, said, first, reading()]);
  };
  // 眼前头一条是哪条、在哪；正读着的那条露着
  const eye = () => { const one = names().find((each) => box(each).bottom > 70); return `${one?.dataset.prompt} ${one && Math.round(box(one).y)}`; };
  const shown = () => { const b = box(S.$('.prompt-name[data-on]')); return (b.y >= 70 && b.bottom <= innerHeight) || JSON.stringify(b); };
  // 眼前的题目各在哪；一条换到最后那一组去（后台改的）；除了 gone，原来在眼前的都没动
  const stood = () => Object.fromEntries(names().map((one) => [one.dataset.prompt, Math.round(box(one).y)]).filter(([, y]) => y > 70 && y < innerHeight));
  const toLast = (its) => {
    const category = F.prompts.categories.filter((one) => one.kind === 'text').at(-1).id;
    F.prompts.change([its], (was) => was.map((one) => (one.id === its ? { ...one, category, filed: true } : one)));
  };
  const unmoved = (was, gone) => { const now = stood(); return Object.entries(was).every(([key, y]) => key === String(gone) || now[key] === y); };
  // 字多的那条，右边一直长到窗口底
  const tall = () => { const pane = S.$('.prompt-read'), bottom = pane ? box(pane).bottom : 0; return Math.abs(innerHeight - 24 - bottom) < 1.1 || bottom; };
  // 全文那个框自己滚不滚。装不下的才滚：Tab 停得进去，滚到头不带着左边那一列；装得下的什么都不拦，在它上面滚的是左边那一列。
  // 滚轮在这里总落在左上角，不落在鼠标停的地方，所以查样式
  const rolls = () => {
    const el = part('.prompt-box'), more = el.scrollHeight > el.clientHeight + 1;
    const got = [getComputedStyle(el).overscrollBehaviorY === 'contain', el.hasAttribute('tabindex')];
    return got.every((one) => one === more) ? more : JSON.stringify([more, ...got]);
  };
  // 全文、左边那一列各滚到哪了
  const scrolled = () => ({ text: Math.round(part('.prompt-box')?.scrollTop ?? -1), page: Math.round(P.area().scrollTop) });

  const marks = (where) => S.$$(`${where} mark`).length;
  // 全文里头一处搜到的，在框的正中
  const centered = () => {
    const [hit, frame] = [part('.prompt-box mark'), part('.prompt-box')].map((one) => (one ? box(one) : { y: -999, h: 0 }));
    return Math.abs(hit.y + hit.h / 2 - frame.y - frame.h / 2) < 3 || JSON.stringify([hit, frame]);
  };
  // 一条光有字的收藏
  const plain = () => F.items.find((one) => !one.media?.length && !one.video && !one.note && !one.needs_completion).id;
  // 左右两栏谁也不压着谁，没有伸到外面去的
  const apart = () => {
    const [left, right, page] = [box(S.$('.prompt-names')), box(S.$('.prompt-read')), P.area()];
    return (left.right <= right.x && right.right <= innerWidth && page.scrollWidth <= page.clientWidth) || JSON.stringify([left, right, page.scrollWidth]);
  };
  return {
    sample, rename, names, name, heads, part, tap, reading, saying, coded, level, middle, at, read, walk, slip,
    scopeOf, landed, eye, stood, toLast, unmoved, shown, tall, rolls, scrolled, marks, centered, plain, apart,
  };
})());
