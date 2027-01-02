// 窗口里的界面（index.html）上检查用的小工具：shellPage.sh 打开页面后把这一整段交给页面算一次，之后的式子用 window.__shell 里的函数。
window.__shell = (() => {
  const $ = (selector) => document.querySelector(selector);
  const $$ = (selector) => [...document.querySelectorAll(selector)];
  const win = () => $('.win');
  const px = (name, el = document.documentElement) => parseFloat(getComputedStyle(el).getPropertyValue(name)) || 0;
  // 令牌算出来的颜色（和 getComputedStyle 读出来的写法一样，好直接比）
  const color = (name) => {
    const probe = document.createElement('i');
    probe.style.color = `var(${name})`;
    win().append(probe);
    const c = getComputedStyle(probe).color;
    probe.remove();
    return c;
  };
  const shadow = (name) => {
    const probe = document.createElement('i');
    probe.style.boxShadow = `var(${name})`;
    document.body.append(probe);
    const s = getComputedStyle(probe).boxShadow;
    probe.remove();
    return s;
  };
  const box = (el) => {
    const r = el.getBoundingClientRect();
    return { left: Math.round(r.left), right: Math.round(r.right), top: Math.round(r.top), bottom: Math.round(r.bottom), width: Math.round(r.width), height: Math.round(r.height), mid: Math.round(r.top + r.height / 2) };
  };
  const inside = (a, b) => a.left >= b.left - 0.5 && a.right <= b.right + 0.5 && a.top >= b.top - 0.5 && a.bottom <= b.bottom + 0.5;
  const shown = (el) => !!el && el.getBoundingClientRect().width > 0 && getComputedStyle(el).visibility !== 'hidden';
  // 侧栏里列着的来源（编号），从上到下
  const sources = () => $$('.sb-nav [data-source]').map((row) => row.dataset.source);
  const scopeRow = (key) => $(`.sb-scope [data-scope="${key}"]`);
  const title = () => $('.list-pane .tb-h')?.textContent ?? '';
  const detail = () => win().dataset.detail;
  const rows = () => $$('.item-row');
  // 网页发给外框的最后一条某种消息
  const sentLast = (type) => window.__fakeShell.sent.filter((m) => m.type === type).at(-1) ?? null;
  // 一小段能放的视频（checks/pages/clip.webm：3 秒，两种颜色交替，320×180，不写总长，和浏览器录的一样），检查里当「原网站给的那档」视频、X 的动图。
  // 以前是当场用 MediaRecorder 录的：它按真实时间录，电脑一挤就只录进一两帧、一放就到头，重录也一样（待定第 126、205 张）。
  // 这段是用 ffmpeg 做的（没有真内容）：两个 color 源（0x5b7fa6、0xa65b7f，10 帧一秒）隔帧叠，-c:v libvpx -f webm - > clip.webm
  const sampleClip = async () => {
    const answer = await fetch(new URL('../pages/clip.webm', location.href));
    if (!answer.ok) throw new Error(`检查用的那段视频没读到：${answer.status}`);
    return URL.createObjectURL(new Blob([await answer.arrayBuffer()], { type: 'video/webm' }));
  };
  // 接下来出的提示条先不自己走（平时停 4 秒）：后面要去点它上面的「撤销」，电脑一慢就赶不上，点了个空（待定第 90、94、98、203、205 张）。
  // 量它自己什么时候走的检查别用；点完用 letToastsGo 放回来
  const realTimeout = window.setTimeout;
  const holdToasts = () => { window.setTimeout = (run, ms, ...rest) => realTimeout.call(window, run, ms === 4000 ? 60000 : ms, ...rest); return true; };
  const letToastsGo = () => { window.setTimeout = realTimeout; return true; };
  // 要看「收到一半」的样子：holdMotion 以后起的动画（.animate()）一律停在四成处等着，看完 letMotionGo 放它们走完、以后的照常。
  // 不靠把动画放慢几倍：电脑一忙检查晚来几秒，慢放的也早收完了（v0.4.675 拖慢着跑抓到的）
  let heldMotion = null;
  const holdMotion = () => {
    const animate = Element.prototype.animate;
    heldMotion = { animate, runs: [] };
    Element.prototype.animate = function (...how) {
      const run = animate.apply(this, how);
      run.pause();
      run.currentTime = run.effect.getComputedTiming().activeDuration * 0.4;
      heldMotion?.runs.push(run);
      return run;
    };
    return true;
  };
  const letMotionGo = () => {
    Element.prototype.animate = heldMotion.animate;
    // 撤掉的（idle）不再放：放了就又收一遍
    for (const run of heldMotion.runs) if (run.playState === 'paused') run.play();
    heldMotion = null;
    return true;
  };
  // 页面上还有没放完的动画、过渡（一直循环的不算）。
  // 提示条进出不算：它停 4 秒自己淡出，不碰列表和详情的位置；算上它，「开好了、不在动」会在它淡出那一刻偶发不成立
  // （2026-11-20 PR #109 的 CI：废纸篓「打开整张列表的最后一条」，前面 ⌘Z 的提示条正好收起；见 .scratch/检查/issues/08）
  // GitHub 首页输入框里轮流换的例子、底下那一条按键提示也不算：自己来去，不碰别处；检查里时间走得快，例子一直在换
  // 看不见的元素上的也不算（在 visibility: hidden、display: none 里面）：它怎么动，画面都不变。
  // 详情关上时里面那一层淡出，详情那一栏随后藏起来；检查用的 Chrome 有时一直没让这段开始，停在第 0 毫秒一直算「在走」，
  // 等「不在动」的等满 25 秒也等不到，截图里样子却全对（待定第 122 张，2026-12-06 现场印出 div.detail-inner 停在 0 / 180 毫秒）
  const seen = (a) => a.effect?.target?.checkVisibility?.({ visibilityProperty: true, checkVisibilityCSS: true }) !== false;
  // 跟着滚动位置走的（详情最底下那一条左右滑时两头淡出）也不算：它不随时间动，浏览器却一直说它「在走」
  const running = () => document.getAnimations().filter((a) =>
    a.playState === 'running' && a.timeline === document.timeline && a.effect?.getComputedTiming().endTime !== Infinity
    && !a.effect?.target?.closest?.('.toast, .home-find-eg, .home-hints') && seen(a));
  const animating = () => running().length > 0;
  // animating 是真时，还在走的是哪几个：哪个元素、哪样（动画名或过渡的属性）、走到第几毫秒、一共多长。
  // 等「不在动」等满了还没等到的，没过时印出它（写成 `条件 || $S.moving()`），分清是哪一段慢、还是别处有动画一直拖着（待定第 122 张）
  const moving = () => JSON.stringify(running().map((a) => {
    const el = a.effect?.target, name = el ? el.tagName.toLowerCase() + [...el.classList].map((c) => `.${c}`).join('') : '?';
    return { el: name + (a.effect?.pseudoElement ?? ''), what: a.animationName || a.transitionProperty || a.id || '脚本动画',
      at: Math.round(Number(a.currentTime ?? 0)), end: Math.round(Number(a.effect?.getComputedTiming().endTime ?? 0)) };
  }));
  // 某颗按钮在不在报给外框的按钮区里（窗口最上面那一条里，这些地方不拿来拖窗口）。
  // 动画放完才算：侧栏刚开始滑的那一帧报上去的位置和眼前的对得上，下一帧按钮跟着挪了就对不上，不能在那一帧就算报对了
  const reported = (el) => {
    if (animating()) return false;
    const b = box(el);
    return (sentLast('controls')?.rects ?? []).some((r) => Math.abs(r.x - b.left) <= 1 && Math.abs(r.y - b.top) <= 1 && Math.abs(r.w - b.width) <= 1);
  };
  // GitHub 的墙只画看得见的：把叫这个名字的滚到眼前，回它那一块；已经整块看得见的不动
  const bring = async (called) => {
    const area = $('.list-pane .scroller'), drawn = () => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
    const card = () => $$('.list-pane .note-card:not([data-leaving])').find((one) => one.querySelector('.project-name')?.textContent === called);
    const whole = (one) => {
      const r = one.getBoundingClientRect(), a = area.getBoundingClientRect();
      return r.top >= a.top + 110 && r.bottom <= a.bottom;
    };
    if (card() && whole(card())) return card();
    for (let y = 0; y <= area.scrollHeight; y += 500) {
      area.scrollTop = y;
      await drawn();
      if (!card()) continue;
      card().scrollIntoView({ block: 'center' });
      await drawn();
      return card();
    }
    throw new Error('墙上没有 ' + called);
  };
  // 按 ⌥⌘S（和外框以后的菜单栏快捷键一样，键盘事件交给网页）
  const toggleKey = () => window.dispatchEvent(new KeyboardEvent('keydown', { key: 'ß', code: 'KeyS', altKey: true, metaKey: true, bubbles: true, cancelable: true }));
  // ⌘F 打开底下的框，在这一页里搜；ask(true) 是 ⇧⌘F，搜全部
  const ask = (shiftKey = false) => window.dispatchEvent(new KeyboardEvent('keydown',
    { key: shiftKey ? 'F' : 'f', code: 'KeyF', metaKey: true, shiftKey, bubbles: true, cancelable: true }));
  const press = (key) => window.dispatchEvent(new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true }));
  // 列表的按键认的是键的位置（code）：按 J 是 hit('KeyJ', 'j')；一下接一下地按，中间要等画面换好（React 在下一拍才换）
  const hit = (code, key = code) => window.dispatchEvent(new KeyboardEvent('keydown', { code, key, bubbles: true, cancelable: true }));
  const hits = async (code, key, times, gap = 30) => { for (let n = 0; n < times; n++) { hit(code, key); await new Promise((done) => setTimeout(done, gap)); } return true; };
  // 列表里选中的那一行、它离滚动区顶（top）和底（below）多远
  const selected = () => $('.item-row[data-selected]');
  const at = (el) => { const a = listScroller().getBoundingClientRect(), b = el.getBoundingClientRect(); return { top: b.top - a.top, below: a.bottom - b.bottom, height: b.height }; };
  // 按 ⇧⌘↩（铺满窗口阅读）
  const fullKey = () => window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', metaKey: true, shiftKey: true, bubbles: true, cancelable: true }));
  // 按 ⌘1–9（认的是键的位置 Digit1–9，中文输入法下也认）
  const slotKey = (n) => window.dispatchEvent(new KeyboardEvent('keydown', { key: String(n), code: `Digit${n}`, metaKey: true, bubbles: true, cancelable: true }));
  // 按 ⌘[（back）、⌘]（forward）
  const navKey = (dir) => {
    const [code, key] = dir === 'back' ? ['BracketLeft', '['] : ['BracketRight', ']'];
    window.dispatchEvent(new KeyboardEvent('keydown', { code, key, metaKey: true, bubbles: true, cancelable: true }));
  };
  // 触控板两指横划：在列表上每 16ms 来一下，一共 n 下；划到一半记下边上的箭头什么样。
  // tail：划完隔 after 毫秒再来一下 dx（看冷却）。最后等 rest 毫秒（这一次结束、冷却过去）才算划完：swiped() 是 true
  const swipe = (dx, n, { dy = 0, rest = 520, tail = null } = {}) => {
    const state = { done: false, mid: null };
    window.__swipe = state;
    // 每一下都发给眼前的列表（换了页列表是新画的一份，像真手指一样落在新的上面；发给换掉的那份，页面收不到）
    const wheel = (x) => $('.list-pane .scroller').dispatchEvent(new WheelEvent('wheel', { deltaX: x, deltaY: dy, bubbles: true, cancelable: true }));
    let k = 0;
    const step = () => {
      if (k === n) {
        if (tail) setTimeout(() => wheel(tail.dx), tail.after);
        setTimeout(() => (state.done = true), rest);
        return;
      }
      wheel(dx);
      if (k === Math.floor(n / 2)) state.mid = { dir: $('.swipe-nav').dataset.dir ?? '', on: $('.swipe-nav').hasAttribute('data-on') };
      k += 1;
      setTimeout(step, 16);
    };
    step();
  };
  const swiped = () => window.__swipe?.done === true;
  // 正中的坐标「x y」（给真鼠标用）；dx：往右挪多少
  const center = (el, dx = 0) => {
    const r = el.getBoundingClientRect();
    return `${Math.round(r.left + r.width / 2 + dx)} ${Math.round(r.top + r.height / 2)}`;
  };
  // ms 毫秒里每一帧叫一次 each，记完在 frames 上写 done。from 写 'resize' 的从窗口改大小那一刻才开始记：
  // 改大小是另一句命令，电脑忙时好几秒才到，马上就记的话早记完了，一帧滑动都没有（v0.4.675 拖慢着跑抓到的）
  const everyFrame = (ms, from, frames, each) => {
    const start = () => {
      const t0 = performance.now();
      const tick = () => {
        each(Math.round(performance.now() - t0));
        if (performance.now() - t0 < ms) requestAnimationFrame(tick);
        else frames.done = true;
      };
      requestAnimationFrame(tick);
    };
    if (from) window.addEventListener(from, start, { once: true });
    else start();
  };
  // 每一帧记一笔（看跨过分界的那一下是不是一路滑过去）：data-cover、几栏的样子、详情左边缘在哪、列表多宽、离开始记过了几毫秒
  const record = (ms = 1000, from = null) => {
    const frames = [];
    window.__frames = frames;
    everyFrame(ms, from, frames, (t) => {
      const left = Math.round($('.detail-pane').getBoundingClientRect().left);
      frames.push({ cover: win().dataset.cover ?? '', mode: detail(), left, list: Math.round($('.list-pane').getBoundingClientRect().width), t });
    });
  };
  const frames = () => window.__frames ?? [];
  // 从现在起页面里用 .animate() 放的动画都记一笔：放在谁身上（class）、关键帧。moves：这一段有没有位移（transform，或跨过分界时滑的 --cover）
  const watchAnimations = () => {
    window.__anims = [];
    // 再叫一次只是清空重记：已经挂上的不再套一层（套两层每个动画记两笔）
    if (window.__animsWatched) return;
    window.__animsWatched = true;
    const animate = Element.prototype.animate;
    Element.prototype.animate = function (keyframes, timing) {
      window.__anims.push({ el: String(this.className), frames: Array.isArray(keyframes) ? keyframes : [keyframes] });
      return animate.call(this, keyframes, timing);
    };
  };
  const animations = () => window.__anims ?? [];
  const moves = (list) => list.some((f) => 'transform' in f || '--cover' in f);
  // 从现在起侧栏每次浮出、收回记一笔：data-peek 是什么、那一下侧栏放的是哪段 CSS 动画
  const watchPeek = () => {
    window.__peeks = [];
    new MutationObserver(() => window.__peeks.push([win().dataset.peek ?? '', getComputedStyle($('.sb')).animationName])).observe(win(), { attributes: true, attributeFilter: ['data-peek'] });
  };
  const peeks = () => window.__peeks ?? [];
  // 记下的帧里，相邻两帧详情的左边缘有没有「跳」：正常一帧（约 17 毫秒）里挪 200 像素以上算跳。
  // 机器忙时浏览器隔好几帧才画一回，动画照样在走，两帧之间挪得远是应该的，按隔了几帧放宽（2026-12-02 CI 偶发过）；真跳是一帧里瞬移，平时照样抓得到
  const jumped = () => frames().some((f, i, all) => i > 0 && Math.abs(f.left - all[i - 1].left) >= 200 * Math.max(1, (f.t - all[i - 1].t) / 17));
  // 一串数是不是一路往一个方向走（不往回跳）
  const steady = (list, down) => list.every((v, i) => i === 0 || (down ? v <= list[i - 1] : v >= list[i - 1]));
  // 颜色里的不透明度：rgba(…, a) 写着的是 a，不写就是 1
  const alpha = (c) => {
    const m = c.match(/rgba\([^)]*,\s*([\d.]+)\)$/) || c.match(/\/\s*([\d.]+)\s*\)$/);
    return m ? Number(m[1]) : 1;
  };
  // —— 长列表（longList.sh）
  const listScroller = () => $('.list-pane .scroller');
  // 眼前那一行：露在工具栏下面的第一行（照滚动区的 scroll-padding-top），它的编号、排第几、上沿在屏幕上的哪儿
  // 上一行的下沿压在线上、多出不到 1 像素的不算（行高带小数、滚动位置取整，推文列表第一条又正贴着那条线）
  const eye = () => {
    const sc = listScroller();
    const line = sc.getBoundingClientRect().top + px('scroll-padding-top', sc);
    const row = rows().find((r) => r.getBoundingClientRect().bottom > line + 1);
    return row ? { id: row.dataset.itemId, pos: Number(row.getAttribute('aria-posinset')), top: Math.round(row.getBoundingClientRect().top * 10) / 10 } : null;
  };
  // 两个「眼前那一行」是不是同一行、在同一个位置（差不到 1 像素）
  const sameEye = (a, b) => !!a && !!b && a.id === b.id && Math.abs(a.top - b.top) < 1;
  // 画着的几行之间的缝（一行的上沿减上一行的下沿），没有缝、不叠是空的
  const gaps = () => rows().slice(1).map((r, i) => Math.round((r.getBoundingClientRect().top - rows()[i].getBoundingClientRect().bottom) * 10) / 10).filter((g) => g !== 0);
  // 列表问外框要过的每一回（路径）；时间轴数条数的、详情要一条的另算（countRequests、detailRequests）：
  // 一共几条变了时间轴会补数一次，打开一条详情会要一次，都不该算进列表要的
  const sentPaths = () => window.__fakeShell.sent.filter((m) => m.type === 'request').map((m) => m.path);
  // 各来源几条（侧栏的数）、标已读标星的也另算（tallies、marks）
  // 列表要的（侧栏的作者名单不算：有条目变了它隔 0.3 秒再要一次，useAuthors；检查慢一点就会数进来，2026-11-18 第 34 张的 PR 上撞到过）
  const requests = () => sentPaths().filter((path) => !/^\/v1\/(items\/(counts|detail|tallies|mark|pictures)|authors|phone\/waiting|filing\/stuck)/.test(path));
  // 只算要列表的一段（不算按编号再要的：打开一条 0.7 秒后标成读过，后台说它变了，会按编号再要它一回）
  const pages = () => requests().filter((path) => path.startsWith('/v1/items?'));
  const countRequests = () => sentPaths().filter((path) => path.startsWith('/v1/items/counts'));
  const detailRequests = () => sentPaths().filter((path) => path.startsWith('/v1/items/detail'));
  /** 网页标过的每一回（正文读成对象） */
  const marks = () => window.__fakeShell.sent.filter((m) => m.type === 'request' && m.path === '/v1/items/mark').map((m) => JSON.parse(m.body));
  const tallies = () => sentPaths().filter((path) => path === '/v1/items/tallies');
  // 排第 n 的那一条的编号：照假外框存着的整张列表数，那一行画没画着都问得到
  //（跳到最底下时，底下几行量出真实高度后眼前那条钉住不动，最后一条不一定还在画着的那一截里）
  const idOf = (n) => String(window.__fakeShell.items[n - 1]?.id ?? '');
  // ms 毫秒里每一帧记一笔眼前那一行（「编号@上沿」，没有就记「空」），记完 eyeFrames().done 是 true；from 同 record
  const watchEye = (ms, from = null) => {
    const frames = [];
    window.__eyes = frames;
    everyFrame(ms, from, frames, () => {
      const e = eye();
      frames.push(e ? `${e.id}@${e.top}` : '空');
    });
  };
  const eyeFrames = () => window.__eyes ?? [];
  // 记下的每一帧都是同一行、没有空白，上沿离第一帧不到 1 像素（和 sameEye 一样：滚动位置只能停在整像素上，
  // 行高带小数时接进一段以后最多差半个像素，滚动调不了；差 1 像素以上才算跳了。检查第 04 张工单）
  const steadyEye = () => {
    const frames = eyeFrames();
    if (frames.length === 0 || frames.includes('空')) return false;
    const [id, top] = frames[0].split('@');
    return frames.every((f) => f.split('@')[0] === id && Math.abs(Number(f.split('@')[1]) - Number(top)) < 1);
  };
  // 菜单开了又关是谁关的（待定第 165 张：CI 里右键偶发等满了菜单一项都没有）：开页起一直记菜单出现、开始收起、拿掉，
  // 和会让菜单收起的几种事（在别处按下、滚动、按键、窗口失焦、改大小）；只留最近 60 条，每条写开页后第几毫秒
  const menuEvents = [];
  const note = (said, el) => {
    let what = said;
    const tag = el instanceof Element ? `${el.tagName.toLowerCase()}.${[...el.classList].slice(0, 2).join('.')}` : '';
    const name = tag || (el === document ? 'document' : String(el));
    // 右键、菜单出现那一刻各栏滚在哪（滚动的事是到下一帧才发的：先看位置是不是已经变了）
    if (what === 'contextmenu' || what.startsWith('菜单出现')) {
      what += ' 各栏滚在 ' + [...document.querySelectorAll('.scroller')].map((one) => Math.round(one.scrollTop)).join('/');
    }
    menuEvents.push(`${Math.round(performance.now())} ${what} ${name}`);
    if (menuEvents.length > 60) menuEvents.shift();
  };
  new MutationObserver((changes) => {
    for (const c of changes) {
      const menu = c.type === 'attributes' && c.target.classList?.contains('menu');
      if (menu) note(`菜单${c.target.hasAttribute('data-leaving') ? '开始收起' : '不再收起'}`, c.target);
      for (const n of c.addedNodes) if (n instanceof Element && (n.matches('.menu') || n.querySelector('.menu'))) note(`菜单出现 ${size()}`, n);
      for (const n of c.removedNodes) if (n instanceof Element && (n.matches('.menu') || n.querySelector('.menu'))) note('菜单拿掉', n);
    }
  }).observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ['data-leaving'] });
  for (const type of ['pointerdown', 'keydown', 'contextmenu']) {
    document.addEventListener(type, (e) => note(type === 'keydown' ? `keydown:${e.key}` : type, e.target), true);
  }
  // 滚动（菜单开着时才记，滚动一直在发）：哪一栏（列表、详情）滚到多少，整高多少
  document.addEventListener('scroll', (e) => {
    if (!document.querySelector('.menu')) return;
    const el = e.target instanceof Element ? e.target : document.documentElement;
    const pane = el.closest('.detail-pane') ? '详情' : el.closest('.list-pane') ? '列表' : el.closest('.sidebar') ? '侧栏' : '别处';
    note(`scroll ${pane} 到 ${Math.round(el.scrollTop)}/${el.scrollHeight}`, el);
  }, true);
  // 窗口大小：外面（innerWidth）、去掉滚动条的（clientWidth）、整页（scrollWidth）——滚动条冒出来时 client 比 inner 小
  const size = () => {
    const d = document.documentElement;
    return `${innerWidth}x${innerHeight} 去掉滚动条 ${d.clientWidth}x${d.clientHeight} 整页 ${d.scrollWidth}x${d.scrollHeight}`;
  };
  for (const type of ['blur', 'resize']) window.addEventListener(type, () => note(`${type} ${size()}`, 'window'));
  // 不放进下面那一串（那两行已经很长）：检查里用 window.__menuLog()
  window.__menuLog = () => menuEvents.slice();
  return { $, $$, win, px, color, shadow, box, inside, shown, ask, sources, scopeRow, title, detail, rows, sentLast, reported, bring, animating,
    sampleClip, holdToasts, letToastsGo, holdMotion, letMotionGo, moving,
    listScroller, eye, sameEye, gaps, requests, pages, countRequests, detailRequests, marks, tallies, idOf, watchEye, eyeFrames, steadyEye, toggleKey, press, hit, hits, selected, at, fullKey, slotKey, navKey, swipe, swiped, center, record, frames, jumped, watchAnimations, animations, moves, watchPeek, peeks, steady, alpha };
})();
