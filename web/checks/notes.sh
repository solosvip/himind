# 网页检查：图文页（小红书、Instagram，第 1 段第 32 张工单；browserCheck.sh 拼进来跑，接在 articles.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S）。
# 小红书接上了（小红书这条线第 02 张），Instagram 还没接：正式版里藏着（articles.sh 开头照正式版的样子看过侧栏列哪些），
# 这里都用新原型的编造数据看（docs/adr/0007）。
# 新原型的几条改写过来：图文两种排法（分栏时图在上、铺满时左右排，两栏一样高、右边自己滑、每条右边一栏位置一样）、
# 图文作者切换排法（右栏滑过作者再退出铺满，工具栏的作者马上收起）、轮播一次一张（一次轻扫只换一张、惯性里又划一下也算、到头停住、
# 图片框吞掉整次横划不漏给窗口返回前进、框外照样能返回）、卡片墙上下键（↑↓ 去同一列正下方、正上方那张，J K 照旧按时间）。
# 还有：卡片墙怎么排（新到旧从左到右、几列一样宽、不重叠、详情关上变多列）、一张卡片长什么样（比例、几张、悬停的星、两行标题、作者、点赞、分类）、
# 详情里的翻页点、看大图、评论里作者的小标、收藏于哪天、点作者和分类去那一页、打开原文。等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
# Esc 用网页里的按键事件发（$S.press），不用 ab press：后台浏览器里按 Esc 会让页面算成「看不见了」，不再画新的一帧，卡片墙、两种排法等量宽度的都停住。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__nt = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const wait = (ms) => new Promise((done) => setTimeout(done, ms));
  const cards = () => $$('.list-pane .note-card');
  const card = (id) => $(`.list-pane .note-card[data-item-id="${id}"]`);
  const item = (id) => F().items.find((one) => one.id === Number(id));
  const notes = (src) => F().items.filter((one) => one.source === src && !one.trashed && one.note).sort((a, b) => b.saved_at.localeCompare(a.saved_at));
  const counted = (src, n) => notes(src).find((one) => one.note.count === n);
  const goSource = (id) => { $(`.sb-nav [data-source="${id}"]`).click(); return true; };
  const open = (id) => { card(id).click(); return true; };
  // 详情里眼前那一份（换一条时旧的那份 detail-ghost 盖在原处淡出，不算）
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => $$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const detail = () => d('.note-detail');
  const frame = () => d('.note-frame');
  const panel = () => d('.note-side');
  const page = () => $('.detail-pane .detail-body:not(.detail-ghost) > .scroller');
  const side = () => !!detail()?.hasAttribute('data-side');
  const at = () => d('.note-count')?.textContent ?? (frame() ? '1/1' : '');
  const box = (el) => { const r = el.getBoundingClientRect(); return { x: Math.round(r.left), y: Math.round(r.top), w: Math.round(r.width), h: Math.round(r.height), r: Math.round(r.right), b: Math.round(r.bottom) }; };
  const px = (name) => S.px(name);
  const ratio = (id) => { const c = item(id).note.cover; return Math.max(3 / 4, Math.min(4 / 3, c.width / c.height)); };
  // 详情里第 k 张图自己的比例（照它画出来的原尺寸；还没画出来是 NaN）
  const own = (k) => { const img = dd('.note-slide img')[k]; return img?.naturalWidth ? img.naturalWidth / img.naturalHeight : NaN; };
  const titleOn = () => d('.tb')?.dataset.title === 'on';
  // 作者那一行露在工具栏下面、没被滚出看得见的地方
  // 有尽头的动画（详情开关、铺满时各栏滑动、卡片挪位）都停了；一直转的（加载中的小圆点）不算
  const still = () => document.getAnimations().every((one) => one.playState !== 'running' || one.timeline !== document.timeline
    || one.effect?.getComputedTiming().endTime === Infinity);
  const shown = () => { const h = d('.note-author')?.getBoundingClientRect(), tb = d('.tb')?.getBoundingClientRect(), sc = page()?.getBoundingClientRect(); return !!h && !!tb && !!sc && h.top >= tb.bottom - 0.5 && h.bottom <= sc.bottom + 0.5; };
  const full = async (on) => { if ((S.detail() === 'full') !== on) { S.fullKey(); await wait(900); } return true; };
  // 触控板两指横划，照新原型 轮播一次一张.js：手指在板上约 0.1 秒（deltaX 由小变大），抬手后系统接着送越来越小的惯性（从 34 起每帧乘 0.95，约 1.4 秒）
  const send = (dx, cancelable = true) => frame()?.dispatchEvent(new WheelEvent('wheel', { deltaX: dx, deltaY: 0, bubbles: true, cancelable }));
  const finger = async (dir, cancelable = true) => { for (const dx of [2, 6, 12, 20, 28, 34]) { send(dir * dx, cancelable); await wait(16); } };
  const coast = async (dir, n = Infinity, cancelable = true) => { let k = 0; for (let dx = 34; dx > 0.5 && k < n; dx *= 0.95, k++) { send(dir * dx, cancelable); await wait(16); } };
  const flick = async (dir, cancelable = true) => { await finger(dir, cancelable); await coast(dir, Infinity, cancelable); await wait(400); return at(); };
  const drag = async () => { for (let k = 0; k < 50; k++) { send(6); await wait(16); } await wait(400); return at(); };
  const twice = async () => { await finger(1); await coast(1, 12); await finger(1); await coast(1); await wait(400); return at(); };
  const half = async (dir) => { await finger(dir); await coast(dir, 12); return at(); };
  const navHidden = (s) => { const b = d(`.note-nav[data-side="${s}"]`); return !b || getComputedStyle(b).display === 'none'; };
  const arrow = (key) => window.dispatchEvent(new KeyboardEvent('keydown', { key, code: key, bubbles: true, cancelable: true }));
  const cols = () => new Set(cards().map((c) => Math.round(c.getBoundingClientRect().left))).size;
  const overlap = () => { const b = cards().map((c) => c.getBoundingClientRect()); return b.some((a, i) => b.some((o, j) => j > i && a.left < o.right - 1 && o.left < a.right - 1 && a.top < o.bottom - 1 && o.top < a.bottom - 1)); };
  const selected = () => $('.list-pane .note-card[data-selected]');
  const sent = (type) => F().sent.filter((m) => m.type === type).at(-1) ?? null;
  return { d, dd, still, shown, cards, card, item, notes, counted, goSource, open, detail, frame, panel, page, side, at, box, px, ratio, own,
      titleOn, full, flick, drag, twice, half, navHidden, arrow, cols, overlap, selected, sent, wait };
})();
JS
)" >/dev/null
N=window.__nt
# 几段都要的几条：四张图的、两张图的、只有一张的（没有是 0）
x4=$(ab eval "$N.counted('xhs', 4).id" | tr -d '"')
x2=$(ab eval "$N.counted('xhs', 2).id" | tr -d '"')
x1=$(ab eval "$N.counted('xhs', 1)?.id ?? 0" | tr -d '"')
# 点侧栏进小红书，自动开着第一张，等停稳（检查自己的准备）
to_xhs() {
  ab eval "$N.goSource('xhs')" >/dev/null
  expect "到小红书，开着第一张、停稳了（检查自己的准备）" "$S.title().startsWith('全部笔记') && $S.detail() === 'split' && $N.cards().length > 0 && $N.still()"
}

if section 1 卡片墙; then
expect "侧栏照来源名单的顺序列出收过的：小红书、Instagram 也在名单的位置上（X、Reddit、Instagram、YouTube、公众号、小红书……）" \
  "JSON.stringify($S.sources()) === JSON.stringify(['x', 'reddit', 'ins', 'youtube', 'wechat', 'xhs', 'douyin', 'bili', 'video', 'web', 'file']) \
|| JSON.stringify($S.sources())"
ab eval "$N.goSource('xhs')" >/dev/null
expect "点侧栏的小红书：列表的标题叫「全部笔记」，是一张张卡片（不是一行行）" "$S.title().startsWith('全部笔记') && $N.cards().length > 0 && !$S.rows().length"
expect "进小红书自动打开第一张：右边是它的详情" "$S.detail() === 'split' && $N.d('.note-title')?.textContent === $N.item($N.cards().find((c) => c.getAttribute('aria-posinset') === '1').dataset.itemId).note.title"
expect "小红书的侧栏里也有「全部作者」那一行" "$S.scopeRow('作者')?.querySelector('.nav-row-label')?.textContent === '全部作者'"
expect "卡片几列一样宽、互不重叠（防估的高和画出来的不一样时叠在一起）" "$N.cards().length > 1 && new Set($N.cards().map((c) => Math.round(c.getBoundingClientRect().width))).size === 1 && !$N.overlap()"
expect "按新到旧从左到右：第一排从左到右是第一、第二张" "(() => { const [a, b] = ['1', '2'].map((n) => $N.cards().find((c) => c.getAttribute('aria-posinset') === n).getBoundingClientRect()); return Math.abs(a.top - b.top) < 1 && a.left < b.left; })()"
expect "一张卡片：图（比例夹在 3:4 和 4:3 之间）、几张图时左上角「1/4」、两行以内的标题（15、不加粗）、头像 · 作者 · 收藏时间，时间齐到图的右边" "(() => {
  const c = $N.card($x4), box = (one) => c.querySelector(one).getBoundingClientRect(), img = box('.card-img');
  const t = c.querySelector('.card-title'), look = getComputedStyle(t);
  return img.height / img.width <= 4 / 3 + 0.01 && img.height / img.width >= 3 / 4 - 0.01 && c.querySelector('.card-count')?.textContent === '1/4'
    && t.getBoundingClientRect().height <= 2 * parseFloat(look.lineHeight) + 1 && look.fontSize === '15px' && look.fontWeight === '400'
    && !!c.querySelector('.card-meta .avatar') && c.querySelector('.card-who').textContent === $N.item($x4).author_name
    && Math.abs(box('.card-time').right - img.right) < 0.5; })()"
expect "只有一张图的不写「1/1」" "$x1 === 0 || !$N.card($x1).querySelector('.card-count')"
expect "图下面只有标题、谁和什么时候两样：分类、点赞数在详情里（防：卡片高高低低、一堆小字）" "$N.cards().every((c) => c.children.length === 3 && !c.textContent.includes('#'))"
expect "不垫灰底块：选中的是图外面一圈，和图之间隔一道缝；没选中的没有" "(() => {
  const ring = (c) => getComputedStyle(c.querySelector('.card-img')), on = $N.selected(), off = $N.cards().find((c) => c !== on);
  return getComputedStyle(on, '::before').display === 'none' && ring(on).outlineWidth === '2px' && ring(on).outlineOffset === '2px'
    && ring(on).outlineColor !== 'rgba(0, 0, 0, 0)' && ring(off).outlineColor === 'rgba(0, 0, 0, 0)'; })()"
expect "右上角的按钮平时藏着：标星、放进分类、更多（和一行一条的列表同一组）" "$N.cards().every((c) => getComputedStyle(c.querySelector('.card-acts')).opacity === '0') \
  && [...$N.card($x4).querySelectorAll('.card-acts .row-button')].map((b) => b.getAttribute('aria-label')).join('|') === '标星|放进分类|更多'"
ab eval "$N.card($x4).querySelector('[data-act=star]').click()" >/dev/null
expect "点星：标上星（交给后台），角上一颗小金星一直在；不打开别的" "$N.item($x4).starred === true && !!$N.card($x4).querySelector('.card-star')"
ab eval "$N.card($x4).querySelector('[data-act=star]').click()" >/dev/null
expect "再点取消标星" "$N.item($x4).starred === false"
# 先等卡片墙停稳再数几列：详情打开时卡片从原来的位置滑到新位置，量在半路（或者滑的那段卡住）数出来的是原来那几列（待定第 111 张）
expect "分栏时卡片墙停稳了，才数几列（检查自己的准备）" "!$S.animating() || $S.moving()"
two=$(ab eval "$N.cols()")
ab eval "$S.press('Escape')" >/dev/null
# 没过时印出现场（待定第 111 张：2026-12-04 #361 的 CI 偶发没过、等满 25 秒还不对，当时只印了 false）：详情关没关、关之前和现在几列、
# 卡片有几种宽、叠没叠、列表那一栏的左右边、卡片最右伸到哪（待定第 15 张那回是墙照变宽以后排了、列表的宽没跟上，卡片伸出列表）
expect "关上详情：列表变宽，卡片墙照新的宽多排几列，还是一样宽、不重叠" \
  "$S.detail() === 'none' && $N.cols() > $two && new Set($N.cards().map((c) => Math.round(c.getBoundingClientRect().width))).size === 1 && !$N.overlap() || \
  JSON.stringify({ detail: $S.detail(), before: $two, cols: $N.cols(), \
  widths: [...new Set($N.cards().map((c) => Math.round(c.getBoundingClientRect().width)))], \
  overlap: $N.overlap(), pane: (({ left, right }) => [Math.round(left), Math.round(right)])($S.\$('.list-pane').getBoundingClientRect()), \
  right: Math.round(Math.max(...$N.cards().map((c) => c.getBoundingClientRect().right))) })"

no_page_errors "图文：卡片墙"
fi

if section 2 卡片墙重排和上下键; then
to_xhs
expect "分栏时卡片墙停稳了，才数几列（检查自己的准备）" "!$S.animating() || $S.moving()"
two=$(ab eval "$N.cols()")
ab eval "$S.press('Escape')" >/dev/null
expect "关上详情，卡片墙多排几列（检查自己的准备）" "$S.detail() === 'none' && $N.cols() > $two && $N.still()"
# —— 关上详情马上又打开，变宽还没开始就被拦回去：卡片墙照真的宽重排（2026-11-26 CI 上偶发「按 ↓（第 2 下）」没过，待定第 15 张）
# 慢的机器上下一帧来得晚：按 Esc 以后卡片墙已经照变宽以后的宽排好、浏览器也报过一次大小，宽度却还没动，这时又打开，变宽被拦回去，
# 宽度一下没变、不会再报大小。照这个顺序造：变宽先停在等待期（宽度不动），排好、等三帧，再不留过渡地打开
ab eval "$N.open($N.cards().find((c) => c.getAttribute('aria-posinset') === '1').dataset.itemId)" >/dev/null
expect "（再打开第一张，等停稳）" "$S.detail() === 'split' && $N.cols() === $two && $N.still()"
ab eval "(async () => { const frame = () => new Promise((done) => requestAnimationFrame(() => done())); const pane = $S.\$('.list-pane'); pane.style.transitionDelay = '2s'; $S.press('Escape'); for (let n = 0; $N.cols() <= $two && n < 100; n++) await frame(); for (let n = 0; n < 3; n++) await frame(); pane.style.transition = 'none'; $N.open($N.cards().find((c) => c.getAttribute('aria-posinset') === '1').dataset.itemId); for (let n = 0; n < 3; n++) await frame(); pane.style.transition = ''; pane.style.transitionDelay = ''; return true; })()" >/dev/null
expect "关上详情马上又打开、变宽被拦回去：卡片墙照真的宽重排回原来的列数，不卡在变宽以后的排法、伸出列表" "(() => { const w = $S.\$('.list-pane .card-wall'); return $S.detail() === 'split' && $N.cols() === $two && $N.cards().every((c) => parseFloat(c.style.left) + parseFloat(c.style.width) <= w.clientWidth + 1); })()"

# —— 卡片墙上 ↑↓ 按眼睛看到的走，J K 照旧按时间（新原型 卡片墙上下键.js）
ab eval "$N.open($N.cards().find((c) => c.getAttribute('aria-posinset') === '1').dataset.itemId)" >/dev/null
expect "点一张打开它（选中的图外面一圈）" "$S.detail() === 'split' && $N.selected()?.getAttribute('aria-posinset') === '1'"
# 记「原来在哪」、比「现在在哪」都等卡片停稳：打开详情时列表变窄、宽度变了卡片滑到新位置，都是动画；
# 慢的机器上记在动画半路，按完再比就差几个像素（2026-11-25、26 CI 上偶发「不跳到旁边一列」没过，待定第 15 张）
for n in 1 2; do
  expect "卡片停稳了（第 $n 下之前）" "$N.still()"
  ab eval "window.__was = (() => { const r = $N.selected().getBoundingClientRect(); return { id: $N.selected().dataset.itemId, x: Math.round(r.left), y: r.top + $S.listScroller().scrollTop }; })(); $N.arrow('ArrowDown')" >/dev/null
  expect "按 ↓（第 $n 下）：去同一列正下方那张，不跳到旁边一列" "(() => { const s = $N.selected(); if (!s || s.dataset.itemId === window.__was.id || !$N.still()) return false; const r = s.getBoundingClientRect(); return Math.round(r.left) === window.__was.x && r.top + $S.listScroller().scrollTop > window.__was.y; })()"
done
expect "卡片停稳了（按 ↑ 之前）" "$N.still()"
ab eval "window.__was = (() => { const r = $N.selected().getBoundingClientRect(); return { id: $N.selected().dataset.itemId, x: Math.round(r.left), y: r.top + $S.listScroller().scrollTop }; })(); $N.arrow('ArrowUp')" >/dev/null
expect "按 ↑：回到同一列上面那张" "(() => { const s = $N.selected(); if (!s || s.dataset.itemId === window.__was.id || !$N.still()) return false; const r = s.getBoundingClientRect(); return Math.round(r.left) === window.__was.x && r.top + $S.listScroller().scrollTop < window.__was.y; })()"
ab eval "window.__pos = Number($N.selected().getAttribute('aria-posinset')); $S.hit('KeyJ', 'j')" >/dev/null
expect "按 J：照旧是按时间的下一张" "Number($N.selected()?.getAttribute('aria-posinset')) === window.__pos + 1"

no_page_errors "图文：卡片墙重排和上下键"
fi

if section 3 详情两种排法; then
to_xhs
# —— 详情两种排法（新原型 图文两种排法.js、图文作者切换排法.js）
# 上面按键让墙滚了，四张图的那张可能滚出去、被长列表收掉了（CI 上偶发点它时它不在页面上）：滚回顶上、等它画出来再点
ab eval "$S.listScroller().scrollTop = 0" >/dev/null
expect "滚回顶上：四张图的那张又画出来了" "!!$N.card($x4)"
ab eval "$N.open($x4)" >/dev/null
expect "打开四张图的那条" "$N.d('.note-title')?.textContent === $N.item($x4).note.title && !!$N.frame()"
expect "分栏：图在上、字在下，图和正文一样宽（铺满这一栏，不缩在中间），高照第一张图自己的比例（待定第 182 张：不再夹在 3:4 和 4:3 之间、不留灰边）" \
  "(() => { const f = $N.box($N.frame()), c = $N.box($N.detail()); return !$N.side() && f.w === c.w && f.x === c.x &&
      Math.abs(f.h - f.w / $N.own(0)) <= 1; })()"
# 第二张改成 9:16 的竖图（抖音图文常见的那种，比 3:4 还竖）：翻过去框变高、张张画满；翻回来变回去（待定第 182 张）
expect "四张图都画出来了（检查自己的准备）" "$N.dd('.note-slide img').length === 4 && $N.dd('.note-slide img').every((img) => img.naturalWidth > 0)"
ab eval "window.__x4imgs = $N.dd('.note-slide img').map((img, k) => ({ src: img.getAttribute('src'), width: img.naturalWidth,
    height: img.naturalHeight, file: (k + 1) + '.webp', state: 'done' }));
  window.__fakeShell.patchNote($x4, { text: '翻页检查：第二张换成 9:16 的竖图。',
    images: window.__x4imgs.map((one, k) => (k === 1 ? { ...one, width: 900, height: 1600 } : one)) }); true" >/dev/null
# 改过的那份重新要回来、画上了再翻（正文换了就是要回来了），免得翻过去以后才要回来、又落回第一张
expect "改过的那份画上了（检查自己的准备）" "$N.d('.note-text')?.textContent === '翻页检查：第二张换成 9:16 的竖图。'"
ab eval "$N.d('.note-nav[data-side=right]').click(); true" >/dev/null
expect "翻到 9:16 的那张：宽不变、框跟着变高到 16:9 倍，图画满、不放进去露灰底（防：比 3:4 还竖的两边留灰边）" \
  "(() => { const f = $N.box($N.frame()), img = $N.dd('.note-slide .picture')[1]; return $N.at() === '2/4' && $N.still() &&
      Math.abs(f.h - f.w * 16 / 9) <= 1 && img.dataset.fit !== 'contain'; })()"
ab eval "$N.d('.note-nav[data-side=left]').click(); true" >/dev/null
expect "翻回第一张：框变回第一张的高" "(() => { const f = $N.box($N.frame()); return $N.at() === '1/4' && $N.still() && Math.abs(f.h - f.w / $N.own(0)) <= 1; })()"
ab eval "$S.fullKey()" >/dev/null
expect "铺满窗口：左右排，左边图 note-img-w 宽（不再收窄），隔 detail-gutter 是右边一栏 note-side-w 宽" \
  "(() => { if (!$N.side()) return false; const f = $N.box($N.frame()), s = $N.box($N.panel()); return f.w === $N.px('--note-img-w') &&
      s.w === $N.px('--note-side-w') && s.x === f.r + $N.px('--detail-gutter'); })()"
expect "左右排：图高照这张图自己的比例；右边一栏和它同顶、一样高，最高到白块底下留 detail-gutter" \
  "(() => { const f = $N.box($N.frame()), s = $N.box($N.panel()), room = $N.box($N.page()).b - f.y - $N.px('--detail-gutter');
      return $N.still() && s.y === f.y &&
      Math.abs(f.h - f.w / $N.own(0)) <= 1 && Math.abs(s.h - Math.min(f.h, room)) <= 1; })()"
expect "左右排里图也画满：不放进去露灰底" "getComputedStyle($N.d('.note-slide img')).objectFit !== 'contain'"
expect "工具栏左右两组贴着两栏的两边（和别的详情一样框住正文）" \
  "(() => { const tb = $N.d('.tb'), l = tb.firstElementChild.getBoundingClientRect().left,
      r = tb.querySelector('.tb-right').getBoundingClientRect().right; return Math.abs(l - $N.detail().getBoundingClientRect().left) <= 1 &&
          Math.abs(r - $N.panel().getBoundingClientRect().right) <= 1; })()"
ab eval "$N.item($x4) && window.__fakeShell.patchNote($x4, { text: '这条检查用的正文足够长，右边那一栏可以一直往下滑。'.repeat(80) })" >/dev/null
expect "正文很长时右边一栏自己能滑；整页只在图比右边一栏高时才多出那一截" \
  "(() => { const f = $N.box($N.frame()), s = $N.box($N.panel()); return $N.panel().scrollHeight > $N.panel().clientHeight + 100 &&
      $N.page().scrollHeight - $N.page().clientHeight <= Math.max(0, f.h - s.h) + 1; })()"
# 记下位置之前等铺满的动画都停稳（慢的机器上前面几条在动画还没完时就过了，记下的是半路上的位置）。
# 下面记图在哪、记右边的位置都要它：原来这一条在记图之后，记下的图的位置可能是半路上的（待定第 125 张）
expect "铺满的动画都停稳了" "$N.still()"
ab eval "window.__f = $N.box($N.frame()); $N.panel().scrollTop = $N.panel().scrollHeight" >/dev/null
# 一次查三样，没过时印出是哪一样（待定第 125 张：CI 上偶发等满了只印 false）：
# 图原来、眼下在哪；整页滑了多少；右边一栏滑到哪、多高；工具栏写着什么；作者那一行的下沿和右边一栏的上沿
expect "滑右边一栏：图不动、页面不动；滑过作者那一行，工具栏淡入作者" "($N.box($N.frame()).y === window.__f.y && $N.page().scrollTop === 0 && $N.titleOn()) \
  || JSON.stringify({ frame: [window.__f.y, $N.box($N.frame()).y], page: $N.page().scrollTop, \
    side: [$N.panel().scrollTop, $N.panel().scrollHeight, $N.panel().clientHeight], title: $N.d('.tb')?.dataset.title, \
    head: Math.round($N.d('[data-author-head]')?.getBoundingClientRect().bottom ?? -1), top: Math.round($N.panel().getBoundingClientRect().top) })"
# 左右排里翻到 9:16 那张（比右边一栏高）：整页能往下滚看全，右边一栏停在原位不走（待定第 182 张）；看完翻回第一张、右边一栏照旧滑到底
ab eval "$N.panel().scrollTop = 0; $N.d('.note-nav[data-side=right]').click(); true" >/dev/null
expect "左右排翻到 9:16 那张：图那一栏宽不变、高是宽的 16/9，比右边一栏高；右边一栏最高到白块底下" \
  "(() => { const f = $N.box($N.frame()), s = $N.box($N.panel()); return $N.at() === '2/4' && $N.still() && f.w === $N.px('--note-img-w') &&
      Math.abs(f.h - f.w * 16 / 9) <= 1 && f.h > s.h; })()"
ab eval "window.__f0 = $N.box($N.frame()).y; window.__s0 = $N.box($N.panel()).y; $N.page().scrollTop = 200; true" >/dev/null
expect "整页往下滚：图跟着上去，右边一栏停在原位（防：图比窗口高时字跟着滚走）" \
  "$N.page().scrollTop === 200 && $N.box($N.frame()).y === window.__f0 - 200 && $N.box($N.panel()).y === window.__s0"
ab eval "$N.page().scrollTop = 0; $N.d('.note-nav[data-side=left]').click(); true" >/dev/null
expect "滚回顶上、翻回第一张" "$N.page().scrollTop === 0 && $N.at() === '1/4' && $N.still()"
ab eval "$N.panel().scrollTop = $N.panel().scrollHeight; true" >/dev/null
expect "右边一栏又滑到底，工具栏写着作者（退出铺满前的样子）" "$N.titleOn()"
ab eval "$S.fullKey()" >/dev/null
expect "退出铺满：回到图在上、字在下；作者那一行重新露出来，工具栏的作者马上收起（不用再滑一下）" "!$N.side() && $S.detail() === 'split' && $N.box($N.frame()).w === $N.box($N.detail()).w && $N.shown() && !$N.titleOn()"
no_page_errors "图文：详情两种排法"
fi

if section 4 两种排法换着条看; then
# 四张图那条铺满时两栏在哪，记下来给别的条比：正文换成很长的，和第 3 段量的时候一样
to_xhs
ab eval "$N.open($x4)" >/dev/null
expect "打开四张图那条（检查自己的准备）" "$N.d('.note-title')?.textContent === $N.item($x4).note.title && !!$N.frame()"
ab eval "window.__fakeShell.patchNote($x4, { text: '这条检查用的正文足够长，右边那一栏可以一直往下滑。'.repeat(80) })" >/dev/null
ab eval "$S.fullKey()" >/dev/null
expect "铺满、停稳了，右边一栏自己能滑（检查自己的准备）" "$N.side() && $N.still() && $N.panel().scrollHeight > $N.panel().clientHeight + 100"
ab eval "window.__right = { f: $N.frame().getBoundingClientRect().right,
  s: $N.panel().getBoundingClientRect().left, bar: $N.page().offsetWidth - $N.page().clientWidth }" >/dev/null
ab eval "$S.fullKey()" >/dev/null
expect "退出铺满（检查自己的准备）" "!$N.side() && $S.detail() === 'split'"
ins_sq=$(ab eval "$N.notes('ins').find((one) => one.note.cover && one.note.cover.width === one.note.cover.height)?.id ?? 0" | tr -d '"')
for one in "xhs:$x2" "ins:$ins_sq"; do
  src=${one%%:*}; id=${one#*:}
  ab eval "$N.goSource('$src')" >/dev/null
  expect "到 $src" "$N.cards().length > 0 && !!$N.card($id)"
  ab eval "$N.open($id)" >/dev/null
  expect "打开 $src 的 $id" "$N.d('.note-title')?.textContent === $N.item($id).note.title"
  ab eval "$S.fullKey()" >/dev/null
  expect "$src 的 $id 铺满：左右排，右边一栏和别的那条在同一个位置、图的右边贴着同一条线（翻下一条时字不跳）" "(() => { const f = $N.frame().getBoundingClientRect().right, s = $N.panel().getBoundingClientRect().left; return ($N.side() && Math.abs(f - window.__right.f) <= 1 && Math.abs(s - window.__right.s) <= 1) || JSON.stringify({ side: $N.side(), f, s, was: window.__right, bar: $N.page().offsetWidth - $N.page().clientWidth }); })()"
  ab eval "$S.fullKey()" >/dev/null
  expect "$src 的 $id 退出铺满" "!$N.side() && $S.detail() === 'split'"
done
expect "方图那条（$ins_sq）：分栏时图是正方形" "(() => { const f = $N.box($N.frame()); return Math.abs(f.w - f.h) <= 1; })()"
# Instagram 也走一遍「右栏滑过作者、再退出铺满」（新原型 图文作者切换排法.js 两个来源都查）
ab eval "window.__fakeShell.patchNote($ins_sq, { text: '这条检查用的 Instagram 正文足够长，右边那一栏可以一直往下滑。'.repeat(80) })" >/dev/null
ab eval "$S.fullKey()" >/dev/null
expect "Instagram 铺满：左右排，正文很长时右边一栏自己能滑" "$N.side() && $N.panel().scrollHeight > $N.panel().clientHeight + 100"
ab eval "$N.panel().scrollTop = $N.panel().scrollHeight" >/dev/null
expect "Instagram：右边滑过作者那一行，工具栏淡入作者" "$N.titleOn()"
ab eval "$S.fullKey()" >/dev/null
expect "Instagram 退出铺满：回到图在上、字在下；作者那一行重新露出来，工具栏的作者马上收起" "!$N.side() && $S.detail() === 'split' && $N.shown() && !$N.titleOn()"

no_page_errors "图文：两种排法换着条看"
fi

# —— 轮播（新原型 轮播一次一张.js）
if section 5 轮播; then
ab eval "$N.goSource('xhs')" >/dev/null
expect "回到小红书" "!!$N.card($x4)"
ab eval "$N.open($x4)" >/dev/null
expect "打开四张图的笔记，停在第一张「1/4」；下面四个翻页点，第一个是小红书红" "$N.at() === '1/4' && $N.dd('.note-dots > i').length === 4 && getComputedStyle($N.d('.note-dots > i[data-on]')).backgroundColor === $S.color('--c-xhs-red')"
ab eval "$N.flick(1)" >/dev/null
expect "往后轻扫一次，只换到第二张（抬手后的惯性不多翻）" "$N.at() === '2/4'"
ab eval "$N.flick(1)" >/dev/null
expect "再轻扫一次，第三张；翻页点跟着走" "$N.at() === '3/4' && $N.dd('.note-dots > i')[2].hasAttribute('data-on')"
ab eval "$N.flick(-1)" >/dev/null
expect "往前轻扫一次，回到第二张" "$N.at() === '2/4'"
no_page_errors "图文：轮播"
fi

if section 6 轮播连着划、两张图; then
to_xhs
x5=$(ab eval "$N.counted('xhs', 5).id" | tr -d '"')
ab eval "$N.open($x5)" >/dev/null
expect "打开五张图的那条" "$N.at() === '1/5'"
ab eval "$N.drag()" >/dev/null
expect "手指慢慢拖 0.8 秒（还是一次划动）：也只换一张" "$N.at() === '2/5'"
ab eval "$N.twice()" >/dev/null
expect "惯性还没停又往后划一下：这一下也算，再换一张，不被吞掉" "$N.at() === '4/5'"
ab eval "$N.half(1)" >/dev/null
expect "往后划到最后一张" "$N.at() === '5/5'"
ab eval "$N.flick(-1)" >/dev/null
expect "惯性还没停马上往回划：回到第四张" "$N.at() === '4/5'"
ab eval "$N.open($x2)" >/dev/null
expect "两张图：第一张左边的箭头藏起来，右边的在" "$N.at() === '1/2' && $N.navHidden('left') && !$N.navHidden('right')"
ab eval "$N.arrow('ArrowLeft')" >/dev/null
ab eval "$N.wait(300)" >/dev/null
expect "第一张按 ←：不绕到最后一张" "$N.at() === '1/2'"
ab eval "$N.arrow('ArrowRight')" >/dev/null
expect "按 →：第二张；右边的箭头藏起来，左边的在" "$N.at() === '2/2' && !$N.navHidden('left') && $N.navHidden('right')"
ab eval "$N.arrow('ArrowRight')" >/dev/null
ab eval "$N.wait(300)" >/dev/null
expect "最后一张按 →：不绕回第一张" "$N.at() === '2/2'"
ab eval "$N.arrow('ArrowLeft')" >/dev/null
expect "按 ←：回到第一张" "$N.at() === '1/2'"
ab eval "$N.flick(1)" >/dev/null
expect "两张图：往后轻扫一次到第二张，不自己滑回第一张" "$N.at() === '2/2'"
ab eval "$N.flick(1)" >/dev/null
expect "最后一张再往后轻扫：停在最后一张，不绕回第一张" "$N.at() === '2/2'"

no_page_errors "图文：轮播连着划、两张图"
fi

if section 7 图片框自己接横划; then
# 图片框横着划永远自己接：到头、单图都不漏给窗口的返回前进；框外的正文照样能返回
ab eval "$N.goSource('x')" >/dev/null
expect "先去 X" "$S.title().startsWith('全部推文')"
ab eval "$N.goSource('xhs')" >/dev/null
expect "再回小红书" "!!$N.card($x4)"
ab eval "$N.goSource('wechat')" >/dev/null
expect "再去公众号" "$S.title().startsWith('全部文章')"
ab eval "$S.navKey('back')" >/dev/null
expect "⌘[ 回到小红书：前后都有能去的页" "$S.title().startsWith('全部笔记')"
ab eval "$N.open($x4)" >/dev/null
expect "打开四张图那条" "$N.at() === '1/4'"
ab eval "$N.flick(-1)" >/dev/null
expect "第一张往回划连着惯性：图片框接住整次，不返回上一页，还停在 1/4" "$N.at() === '1/4' && $S.title().startsWith('全部笔记')"
ab eval "$N.flick(-1, false)" >/dev/null
expect "滚轮事件取消不了时（Chrome 一次划动第一下没拦，后面的都不能拦）：第一张往回划也不返回上一页" "$N.at() === '1/4' && $S.title().startsWith('全部笔记')"
ab eval "$N.arrow('ArrowRight'); $N.arrow('ArrowRight'); $N.arrow('ArrowRight')" >/dev/null
expect "按到最后一张" "$N.at() === '4/4'"
ab eval "$N.flick(1)" >/dev/null
expect "最后一张往后划：不前进到下一页，还停在 4/4" "$N.at() === '4/4' && $S.title().startsWith('全部笔记')"
if [[ $x1 != 0 ]]; then
  ab eval "$N.open($x1)" >/dev/null
  expect "单图笔记：没有「1/1」、没有箭头和翻页点" "$N.d('.note-title')?.textContent === $N.item($x1).note.title && !$N.d('.note-count') && !$N.d('.note-nav') && !$N.d('.note-dots')"
  ab eval "$N.flick(-1)" >/dev/null
  expect "单图笔记往回划：图片框照样接住整次，不返回上一页" "$S.title().startsWith('全部笔记') && $N.d('.note-title')?.textContent === $N.item($x1).note.title"
fi
ab eval "(() => { const el = $N.d('.note-title'); const go = async () => { for (let k = 0; k < 10; k++) { el.dispatchEvent(new WheelEvent('wheel', { deltaX: -20, deltaY: 0, bubbles: true, cancelable: true })); await $N.wait(16); } }; go(); return true; })()" >/dev/null
expect "在图外面（标题上）横着划：照样返回上一页（图片框没把整个详情的手势都拦掉）" "$S.title().startsWith('全部推文')"

ab eval "$S.navKey('forward')" >/dev/null
expect "⌘] 回到小红书" "$S.title().startsWith('全部笔记')"
no_page_errors "图文：图片框自己接横划"
fi

# —— 详情里的别的
if section 8 详情里的别的; then
to_xhs
ab eval "$N.open($x4)" >/dev/null
expect "打开四张图那条" "$N.at() === '1/4'"
ab eval "$N.dd('.note-zoom')[0].click()" >/dev/null
expect "点图：看大图打开" "!!$S.\$('.qv')"
ab eval "(document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true })); true" >/dev/null
expect "Esc 关掉看大图，详情还开着" "!$S.\$('.qv') && $S.detail() === 'split'"
expect "收藏于哪天、点赞数" "(() => { const m = $N.d('.note-meta'); return /^收藏于 \\d+月\\d+日/.test(m.textContent) && !!m.querySelector('.note-likes'); })()"
withcmt=$(ab eval "$N.notes('ins').concat($N.notes('xhs')).find((one) => one.source === 'ins' && one.note.title.startsWith('Golden'))?.id ?? 0" | tr -d '"')
if [[ $withcmt != 0 ]]; then
  ab eval "$N.goSource('ins')" >/dev/null
  expect "到 Instagram" "!!$N.card($withcmt)"
  ab eval "$N.open($withcmt)" >/dev/null
  expect "评论：「共 N 条评论」，作者自己回的名字后面标「作者」；Instagram 的翻页点是蓝的" "(() => { const h = $N.d('.note-cmts-h')?.textContent ?? ''; const n = $N.dd('.note-cmt').length; return h === '共 ' + n + ' 条评论' && n > 0 && $N.dd('.note-self').length >= 1 && $N.d('.note-self').textContent === '作者' && getComputedStyle($N.d('.note-dots > i[data-on]')).backgroundColor === $S.color('--c-ig-blue'); })()"
  expect "最底下那一条也有：分类里有「生图提示词」，能复制路径、在访达中显示（防：小红书、Instagram 看不出在哪个分类、找不到文件）" \
    "(() => { const bar = $N.d('.pane-foot .info-bar'), tag = [...(bar?.querySelectorAll('[data-row=categories] .tag-label') ?? [])]; \
      return tag.some((t) => t.textContent === '生图提示词') && !!bar.querySelector('[data-act=copy]')
        && !!bar.querySelector('[data-act=reveal]') && !$N.d('.note-cat'); })()"
  ab eval "[...$N.dd('.info-bar [data-row=categories] .tag-name')].find((b) => b.textContent === '生图提示词').click()" >/dev/null
  expect "点分类标签：去这个分类" "$S.title() === '生图提示词'"
  ab eval "$S.navKey('back')" >/dev/null
  expect "⌘[ 回来" "$S.title().startsWith('全部帖子') && !!$N.d('.note-detail')"
  ab eval "[...document.querySelectorAll('.detail-pane .tb-right button')].find((b) => b.getAttribute('aria-label')?.startsWith('在浏览器打开')).click()" >/dev/null
  expect "点「打开原文」：交给外框用浏览器打开这条的网址" "$N.sent('open')?.url === $N.item($withcmt).url"
  ab eval "$N.d('.note-name').click()" >/dev/null
  expect "点作者名：去这个作者的作者页（有「‹」回来）" "$S.title().includes($N.item($withcmt).author_name) && !!$S.\$('.list-pane .tb [aria-label^=\"返回\"]')"
  ab eval "$S.navKey('back')" >/dev/null
  expect "⌘[ 回来" "$S.title().startsWith('全部帖子')"
fi
ab eval "$N.card($x4) ? 0 : $N.goSource('xhs')" >/dev/null
expect "回到小红书的卡片墙" "!!$N.card($x4)"
ab eval "window.__open = $N.d('.note-title')?.textContent; $N.card($x4).querySelector('.card-who').click()" >/dev/null
expect "卡片上点作者名：去这位作者的作者页（有「‹」回来）" "$S.title().includes($N.item($x4).author_name) && !!$S.\$('.list-pane .tb [aria-label^=\"返回\"]')"
ab eval "$S.navKey('back')" >/dev/null
expect "⌘[ 回来" "$S.title().startsWith('全部笔记')"
no_page_errors "图文：详情里的别的"
fi
