// 知识库几页只用键盘走一遍用的小工具（knowledgeKeys.sh）：一路按 Tab，每走到一处记一笔，再看有没有漏的、看不见的、先后不对的。
// 之后的式子用 window.__keys 里的函数。字真露出来的那一块照 knowledgeTextHelpers.js 量，要先装上它。
window.__keys = (() => {
  const q = (selector, root = document) => root.querySelector(selector);
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const shown = (el) => el.checkVisibility({ opacityProperty: false, visibilityProperty: true }) && el.getClientRects().length > 0;

  const STOPS = 'button, a[href], input, textarea, select, [tabindex]';
  const reachable = (root) => all(STOPS, root).filter((el) => el.tabIndex >= 0 && !el.disabled && !el.closest('[inert]') && shown(el));
  /** 读屏念什么（浏览器真给读屏的那棵树由 ab snapshot 看，这里只认有没有名字） */
  const said = (el) => (el.getAttribute('aria-label') || el.textContent.trim() || el.title || el.placeholder || '').replace(/\s+/g, ' ').trim();
  const lined = (el, part) => {
    const s = getComputedStyle(el, part);
    return s.outlineStyle !== 'none' && parseFloat(s.outlineWidth) >= 1;
  };
  /** 看得出走到这儿了：外面有一圈（侧栏的行画在灰块上）；输入框里有光标 */
  const ringed = (el) => el.matches('input, textarea') || lined(el) || lined(el, '::before');
  /**
   * 外面那一圈哪儿画得不对：直角的、离字不到 2 像素的；没毛病是空的。圈画在底下那块底色上的（侧栏、分支页的行）只看圆不圆角，
   * 写在句子里的链接也是，两边紧挨着别的字，没处留空
   */
  const tight = (el) => {
    if (el.matches('input, textarea')) return '';
    const part = lined(el) ? undefined : '::before';
    const s = getComputedStyle(el, part);
    if (!(parseFloat(s.borderTopLeftRadius) > 0)) return '那一圈是直角的';
    if (part || s.display === 'inline') return '';
    const box = el.getBoundingClientRect();
    const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
    const gaps = [];
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      if (!node.nodeValue.trim() || !shown(node.parentElement)) continue;
      for (const ink of window.__text.inks(node, el)) gaps.push(ink.left - box.left, box.right - ink.right, ink.top - box.top, box.bottom - ink.bottom);
    }
    // 写作方法的第一句，「挂在字的左边外面半个字
    const said = q('q', el);
    if (said) gaps.push(said.getBoundingClientRect().left - parseFloat(getComputedStyle(said).fontSize) / 2 - box.left);
    const room = Math.min(99, ...gaps) + parseFloat(s.outlineOffset);
    return room < 1.9 ? `那一圈离字只有 ${Math.round(room * 10) / 10}` : '';
  };
  const SCROLLERS = '.tp-scroll, .kb-lib-scroll, .kt-scroll, .sb-scope';
  /** 列表、分支、主题、条目几页的底下往底下的框淡出：过了这条线（淡到一半）就看不清了 */
  const FADED = 84;
  /** 眼前真看得到：没滚出去、没被工具栏和底下的框盖住、没淡没了 */
  const inSight = (el) => {
    const box = [...el.getClientRects()].find((r) => r.width > 0 && r.height > 0);
    if (!box) return false;
    const [x, y] = [box.left + Math.min(box.width / 2, 60), box.top + Math.min(box.height / 2, 20)];
    const over = document.elementFromPoint(x, y);
    if (!over || ['.askbar', '.tp-dock', '.tb', '.sb-foot'].some((one) => over.closest(one) && !el.closest(one))) return false;
    const scroller = el.closest('.tp-scroll, .kb-lib-scroll, .kt-limb .kt-scroll');
    return !scroller || y <= scroller.getBoundingClientRect().bottom - FADED;
  };
  const walk = { root: null, stops: [], want: [], out: false };
  /** 滚过了：等新滚到的那几行画出来（画两帧；页面不出帧时最多等一秒） */
  let rolled = 0;
  const drawn = () => new Promise((done) => {
    requestAnimationFrame(() => requestAnimationFrame(() => done(true)));
    setTimeout(() => done(true), 1000);
  });
  /** 从 selector 这一块前头开始：下一下 Tab 就走进去；inside 是焦点已经在里面了（弹出的小窗），不去挪它。回这一块里一共有几处停得住 */
  const enter = (selector, inside = false) => {
    const root = q(selector);
    Object.assign(walk, { root, stops: [], want: reachable(root), out: false });
    if (inside) return walk.want.length;
    const before = reachable(document).filter((el) => root.compareDocumentPosition(el) & Node.DOCUMENT_POSITION_PRECEDING).at(-1);
    let start = before;
    if (!start) {
      // 前头什么都没有：在整页最前面垫一颗看不见的
      start = document.createElement('button');
      start.style.cssText = 'position: fixed; opacity: 0;';
      document.body.prepend(start);
    }
    start.focus();
    return walk.want.length;
  };
  /** 刚按完一下 Tab：现在停在哪、看不看得见、念不念得出。走出这一块就不再记 */
  const note = () => {
    const el = document.activeElement;
    if (walk.out || !walk.root.contains(el)) return (walk.out = walk.stops.length > 0);
    const box = el.getBoundingClientRect();
    const at = el.closest(SCROLLERS)?.scrollTop ?? 0;
    const ring = ringed(el);
    walk.stops.push({ el, name: said(el), ring, tight: ring && tight(el), sight: inSight(el), top: box.top + at, left: box.left });
    const moved = at !== rolled;
    rolled = at;
    return moved ? drawn() : true;
  };
  const brief = (el) => `${el.className.toString().split(' ')[0] || el.tagName}「${said(el).slice(0, 14)}」`;
  /** 走到的里面不对劲的：没圈的、念不出的、走到了却看不见的、圈画得贴着字或者是直角的 */
  const wrong = () => walk.stops.flatMap((s) =>
    [!s.ring && '看不出走到了', !s.name && '念不出名字', !s.sight && '走到了却看不见', s.tight].filter(Boolean).map((what) => `${what} ${brief(s.el)}`));
  /** 一开始就在页面上、一路却没走到的。名单很长只走了一截的，只看走到的最后一处前面有没有漏 */
  const missed = () => {
    const end = walk.stops.at(-1)?.el;
    const passed = (el) => walk.out || !!(el.compareDocumentPosition(end) & Node.DOCUMENT_POSITION_FOLLOWING);
    return walk.want.filter((el) => el.isConnected && !walk.stops.some((s) => s.el === el) && passed(el)).map((el) => `没走到 ${brief(el)}`);
  };
  /**
   * 先后和眼睛看的不一样的。blocks 写这一页从前到后有哪几块，逗号隔开，走过去的那块不该再回去；一块里分几栏的用 | 隔开，每一栏从上往下；
   * 后面写 > 的是从左往右
   */
  const jumps = (blocks) => {
    const plan = blocks.split(',').map((block) => block.split('|').map((one) => ({ css: one.replace('>', '').trim(), across: one.includes('>') })));
    const last = new Map();
    let furthest = 0;
    return walk.stops.flatMap((s) => {
      const at = plan.findIndex((columns) => columns.some((one) => s.el.closest(one.css)));
      if (at < 0) return [`不在哪一块里 ${brief(s.el)}`];
      const column = plan[at].find((one) => s.el.closest(one.css));
      const was = last.get(column);
      last.set(column, s);
      const back = at < furthest ? [`走过去了又回到前面 ${brief(s.el)}`] : [];
      furthest = Math.max(furthest, at);
      const side = column.across ? 'left' : 'top';
      return was && s[side] < was[side] - 12 ? [...back, `${brief(was.el)} 之后跳回${column.across ? '左边' : '上面'}的 ${brief(s.el)}`] : back;
    });
  };
  /** 整棵树上每根茎念出来的叶子，合起来一共几片 */
  const leavesSaid = () => all('.kt-name').reduce((sum, el) => {
    const list = el.getAttribute('aria-label').split('：')[1];
    return sum + (list ? Number(/等 (\d+) 个/.exec(list)?.[1] ?? list.split('、').length) : 1);
  }, 0);
  /** 挑出来的毛病一条没有是 true，有就把头几条写出来（check 没过时印的就是它） */
  const fine = (bad) => (bad.length ? `${bad.length} 处：${bad.slice(0, 6).join('；')}` : true);

  return { enter, note, walk, wrong, missed, jumps, leavesSaid, fine };
})();
