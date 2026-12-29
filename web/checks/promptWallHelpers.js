// 「提示词」那一页的检查用的小工具（promptWall.sh、promptFilms.sh）：开好页面以后把这一份放进页面，叫 window.__pp
window.__pp = (() => {
  const S = window.__shell, F = window.__fakeShell;
  const GAP = 8;
  const area = () => S.$('.prompt-pane .scroller');
  const box = (el) => { const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height, right: r.right, bottom: r.bottom }; };
  // 墙上画着的，照先后（展开着的那条、焦点在的那条滚出去了也还画着，不一定挨着）
  const cells = () => S.$$('.prompt-wall [data-cell^="p"]');
  const cell = (id) => S.$(`.prompt-wall [data-cell="p${id}"]`);
  const idOf = (one) => Number(one.dataset.cell.slice(1));
  const list = () => F.prompts.list;
  const of = (one) => list().find((each) => each.id === idOf(one));
  const images = (prompt) => prompt.media.filter((one) => one.role === 'image');
  // 画着的里头，头一条合条件的：回它的编号
  const find = (test) => cells().map(of).find((one) => one && test(one))?.id;

  // 没有在滑、在展开的：连着两回看到的位置一样
  let last = '';
  const still = () => {
    const places = cells().map((one) => one.style.cssText).join();
    const now = [area()?.scrollTop, S.$('.prompt-wall')?.style.cssText, places].join('|'), same = now === last;
    last = now;
    return same && !S.animating();
  };

  // 一排一排：上下有重叠的算一排。离眼前太远、可能只画了半排的不算
  const bands = () => {
    const out = [];
    for (const b of cells().map(box).sort((a, c) => a.y - c.y)) {
      const now = out.at(-1);
      if (now && b.y < now.bottom) {
        now.boxes.push(b);
        now.bottom = Math.max(now.bottom, b.bottom);
      } else out.push({ top: b.y, bottom: b.bottom, boxes: [b] });
    }
    return out.filter((one) => one.top > -300 && one.bottom < innerHeight + 300);
  };
  const near = (a, b) => Math.abs(a - b) < 0.5;
  const besides = (a, b) => a.y < b.bottom - 0.5 && b.y < a.bottom - 0.5;
  const above = (a, b) => a.x < b.right - 0.5 && b.x < a.right - 0.5;
  // 哪里没对齐：左右两边、左右的缝、叠在一起、不是整数点、图变形
  const crooked = () => {
    const wall = box(S.$('.prompt-wall')), out = [];
    bands().forEach(({ boxes }, at) => {
      const left = Math.min(...boxes.map((b) => b.x)), right = Math.max(...boxes.map((b) => b.right));
      if (!near(left, wall.x)) out.push(['左', at, left - wall.x]);
      if (!near(right, wall.right)) out.push(['右', at, wall.right - right]);
      for (const b of boxes) {
        if (!near(b.x, wall.x) && !boxes.some((one) => near(one.right + GAP, b.x) && besides(one, b))) out.push(['缝', at, b.x]);
        if (boxes.some((one) => one !== b && besides(one, b) && above(one, b))) out.push(['叠着', at, b.x]);
        if (![b.x - wall.x, b.w, b.h].every(Number.isInteger)) out.push(['不是整数', at, b.x, b.w]);
      }
    });
    for (const one of cells()) {
      const b = box(one), { width, height } = images(of(one))[0].small, ratio = Math.min(3.5, Math.max(1 / 3, width / height));
      if (Math.abs(b.w / ratio - b.h) > 1.5 + 1 / ratio) out.push(['变形', of(one).title]);
    }
    return out;
  };
  const neat = () => crooked().length === 0 || JSON.stringify(crooked());
  // 墙离这一栏的左右两边一样宽
  const even = () => {
    const wall = box(S.$('.prompt-wall')), pane = box(S.$('.prompt-pane'));
    return (wall.x > pane.x && near(wall.x - pane.x, pane.right - wall.right)) || JSON.stringify([wall, pane]);
  };

  // 画面抬起了多高；有几张抬着
  const raised = (one) => Math.round(box(one).bottom - box(one.querySelector('[data-face]')).bottom);
  const lifted = () => cells().filter((one) => raised(one) > 0).length;
  // 鼠标在画面的右半边动一下，回这时抬了多高。放在 expect 里反复指着也不碍事
  const toRight = (one) => {
    const face = one.querySelector('[data-face]'), b = box(face);
    face.dispatchEvent(new PointerEvent('pointermove', { bubbles: true, clientX: b.right - 10, clientY: b.y + 20 }));
    return raised(one);
  };
  // 鼠标放哪：画面上半截的正中，或者露出来的名字那一行
  const spot = (one, on = 'face') => {
    const b = box(one), y = on === 'name' ? b.bottom - 20 : Math.max(b.y, 90) + 40;
    return `${Math.round(b.x + b.w / 2)} ${Math.round(y)}`;
  };

  // 没有配图的一格：字多大、写不写得下、参数是不是都在一行里，字看不看得见
  const paper = (one) => {
    const el = one.querySelector('[data-bare] .prompt-words');
    const whole = el && [...el.querySelectorAll('.prompt-tight')].every((each) => each.getClientRects().length === 1);
    const over = el && el.scrollHeight > el.clientHeight;
    return el && { size: parseFloat(getComputedStyle(el).fontSize), over, whole, ink: +getComputedStyle(el.closest('[data-face]')).opacity };
  };
  // 两张没有配图的，前一张字少：字少的写得大，两张都写得下、都看得见，参数都没折断
  const papers = ([few, many]) => paper(few).size > paper(many).size && [few, many].map(paper).every((one) => !one.over && one.whole && one.ink === 1);

  const go = () => S.$('.sb-nav [data-prompts]').click();
  const kind = (which) => S.$(`.prompt-kinds [data-kind="${which}"]`).click();
  const words = () => S.$$('.prompt-kinds > button').map((one) => one.textContent).join(' ');
  // 工具栏从左到右：四个字、右边的几颗，都画得出来、谁也不压着谁，两头不出这一栏
  const barFits = () => {
    const pane = box(S.$('.prompt-pane')), all = S.$$('.prompt-kinds > button, .prompt-pane .tb-right > *').map(box);
    const wrong = all.findIndex((one, n) => one.w < 20 || one.x < (n ? all[n - 1].right : pane.x) - 0.5 || one.right > pane.right);
    return wrong < 0 || JSON.stringify([wrong, all.map((one) => [one.x, one.right].map(Math.round)), pane.right]);
  };
  const shelves = () => S.$$('.prompt-shelf').map((one) => one.textContent);
  // 侧栏列着的四类和分组，最底下的废纸篓不算
  const rail = () => S.$$('.sb-scope [data-prompt-scope]:not([data-prompt-scope="trash"])')
    .filter((one) => !one.closest('[inert]')).map((one) => one.dataset.promptScope);
  const row = (scope) => S.$(`.sb-scope [data-prompt-scope="${scope}"]`);
  const lit = () => S.$('.sb-scope [aria-current]')?.dataset.promptScope;
  // 到了侧栏的这一组：标题停在工具栏下面，这一行亮着，工具栏上写着它
  const arrived = (scope) => {
    const name = row(scope).textContent.replace(/\d+/g, ''), head = S.$$('.prompt-shelf').find((one) => one.textContent.replace(/\d+/g, '') === name);
    const top = head ? Math.round(box(head).y) : null, said = S.$('.prompt-where')?.textContent;
    return (top !== null && top > 70 && top < 130 && lit() === scope && said === name) || JSON.stringify([scope, name, top, lit(), said]);
  };
  const tool = (label) => S.$(`.prompt-pane .tb-right [aria-label="${label}"]`);
  const notice = () => S.$('.prompt-line')?.textContent ?? '';
  // 那一行里的按钮；弹出来问的那一句，点哪颗
  const line = (label) => S.$$('.prompt-notice button').find((one) => one.textContent === label || one.getAttribute('aria-label') === label);
  const answer = (label) => S.$$('.confirm-actions button').find((one) => one.textContent === label).click();
  // 正在来的那一格写着什么；墙上摆好的那些各在哪
  const coming = () => S.$('.prompt-wall [data-coming]')?.textContent ?? null;
  const places = () => cells().map((one) => [idOf(one), ...Object.values(box(one)).map(Math.round)].join(':')).join(' ');
  const empty = () => S.$('.prompts-body .empty-state')?.textContent ?? '';
  // 一条只有图的收藏
  const pictured = () => F.items.find((one) => one.media.length > 0 && one.media.every((each) => each.kind === 'image')).id;
  // 从上到下挨着排，谁也不压着谁
  const between = (...some) => some.every((one, k) => k === 0 || box(S.$(some[k - 1])).bottom <= box(S.$(one)).y);

  // —— 展开的那块
  const panel = () => S.$('.prompt-unfold:not([data-gone])');
  const inside = (selector) => panel()?.querySelector(selector) ?? null;
  const open = (id) => cell(id).querySelector('[data-face]').click();
  const title = () => inside('h2')?.textContent;
  const act = (label) => [...panel().querySelectorAll('button')].find((one) => one.textContent.startsWith(label) || one.getAttribute('aria-label') === label);
  const slots = () => [...panel().querySelectorAll('.prompt-slot')].map((one) => one.textContent).join();
  // 开在那一排的正下面，底下的都让开了，没有压着谁。gap：一排和一排之间多宽（图片 8，视频 28）
  const parted = (gap = GAP) => {
    if (!panel() || S.$('.prompt-unfold[data-gone]')) return '还没展开好';
    const p = box(panel()), pushed = (one) => 'belowA' in one.dataset || 'belowB' in one.dataset;
    const over = Math.max(...cells().filter((one) => !pushed(one)).map((one) => box(one).bottom));
    const under = Math.min(...cells().filter(pushed).map((one) => box(one).y));
    return (Math.round(p.y - over) === gap && Math.round(under - p.bottom) >= gap) || JSON.stringify([p.y - over, under - p.bottom]);
  };
  // 上沿露在工具栏下面，下沿没到窗口外面
  const seen = () => { const p = box(panel()); return p.y >= 70 && p.bottom <= innerHeight; };
  // 大图正画着这一张：照它自己的比例
  const alike = (a, b) => Math.abs(a.width / a.height - b.width / b.height) < 0.02;
  const showing = (one) => { const { w, h } = box(inside('.prompt-big')); return alike({ width: w, height: h }, one); };

  const copied = () => S.sentLast('copy')?.text;
  const seek = (text) => {
    const input = S.$('.prompt-find input');
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, text);
    input.dispatchEvent(new Event('input', { bubbles: true }));
  };
  // 题目、全文里有这个词的图片提示词一共几条
  const having = (word) => list().filter((one) => one.kind === 'image' && `${one.title}\n${one.text}`.includes(word)).length;
  const press = (code, more = {}) => {
    const key = code.startsWith('Key') ? code.slice(3).toLowerCase() : code.replace('Digit', '');
    (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { code, key, bubbles: true, cancelable: true, ...more }));
  };
  const right = (one) => {
    const { x, y } = box(one);
    one.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: x + 40, clientY: y + 20 }));
  };
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item');
  // 最新一条提示条上的按钮
  const toast = () => S.$$('.toast:not([data-leaving])').at(-1)?.querySelector('button') ?? null;
  return {
    area, box, cells, cell, idOf, list, of, images, find, still, crooked, neat, even, raised, lifted, toRight, spot, paper, papers,
    go, kind, words, barFits, shelves, rail, row, lit, arrived, tool, notice, line, answer, coming, places,
    empty, pictured, between, panel, inside, open, title, act, slots, parted, seen, alike, showing, copied, seek, having, press, right, menu, toast,
  };
})();
