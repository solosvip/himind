# 网页检查：X 列表每一行的样子（browserCheck.sh 拼进来跑；界面整理第 02 张重写，DESIGN.md「十、布局」一条露多少、推文配图）。
# 头像一栏、右边一栏，右边每样东西左右都对齐；谁和什么时候一行、最要紧的那句、接着的话、网址、图；指到时分类、时间换成按钮；
# 图都在字下面占满整栏：一张、并排一排、左右滑（箭头开头只有向右、中间两颗、到底只有向左）；头像和图没下好时先占好位置，下好了不跳、第一次淡入。
# 最后是只存了链接、待补全的那种（第 1 段第 24 张）：一句浅色说明和「打开原帖」，插件再存一次就原地变回普通推文。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1280 800 >/dev/null  # 自己设窗口大小：分几路跑时，前一个脚本可能改过（原来进来时是 1280×800）
ab open "http://127.0.0.1:$port/web/index.html?images=later" >/dev/null
browser_open=1
rows="[...document.querySelectorAll('.item-row')]"
row="((id) => document.querySelector(\`.item-row[data-item-id=\"\${id}\"]\`))"
wire="((row) => window.__fakeShell.items.find((item) => String(item.id) === row.dataset.itemId))"
px="((name) => parseFloat(getComputedStyle(document.documentElement).getPropertyValue(name)))"
box="((el) => el.getBoundingClientRect())"
near="((a, b) => Math.abs(a - b) < 0.6)"
color="((name) => { const p = document.createElement('i'); p.style.color = \`var(\${name})\`; document.body.append(p); \
  const c = getComputedStyle(p).color; p.remove(); return c; })"
scroller="(() => { let el = document.querySelector('.long-list'); while (el && !(el.scrollHeight > el.clientHeight && /auto|scroll/.test(getComputedStyle(el).overflowY))) el = el.parentElement; return el; })()"
pictures="[...document.querySelectorAll('.item-row .picture')]"

expect "接上假外框，头像和缩略图都还没下好" "window.__fakeShell?.loaded === true && ${rows}.length > 0"
check "头像还没下好：画单字头像，40 宽的圆，写名字的头一个字" "${rows}.every((r) => { const a = r.querySelector('.item-row-avatar'); const b = ${box}(a); return a.classList.contains('avatar-mono') && b.width === ${px}('--avatar-md') && b.height === b.width && getComputedStyle(a).borderRadius === getComputedStyle(document.documentElement).getPropertyValue('--r-full').trim() && [...a.textContent][0] === [...r.querySelector('.item-row-name').textContent][0].toUpperCase(); })"
check "缩略图还没下好：浅灰底占着图的位置，不画坏图" "${rows}.some((r) => r.querySelector('.tw-media')) && ${pictures}.every((p) => p.dataset.phase === 'empty' && !p.querySelector('img'))"
check "头像顶离这一行顶 20，右边那一栏离头像 12，最后一样东西离这一行底 20" "${rows}.every((r) => { const b = ${box}(r), a = ${box}(r.querySelector('.item-row-avatar')), \
  body = ${box}(r.querySelector('.item-row-body')); return ${near}(a.top - b.top, ${px}('--sp-20')) && ${near}(body.left - a.right, ${px}('--sp-12')) \
  && ${near}(b.bottom - Math.max(a.bottom, body.bottom), ${px}('--sp-20')); })"
check "右边那一栏里样样都从同一条线开始：名字、那句、接着的话、网址、图（防：图往里偏、文字往外凸，看着歪）" \
  "${rows}.every((r) => { const left = ${box}(r.querySelector('.item-row-body')).left; \
  const parts = '.item-row-name, .item-row-lead, .item-row-rest, .item-row-links, .tw-media-cell:first-child'; \
  return [...r.querySelectorAll(parts)].every((el) => ${near}(${box}(el).left, left)); })"
check "名字、分类、时间是同一种 13 号灰字，在一行里；那句 15 半粗最深，接着的话 15 常规浅一档，都是 22 一行" "(() => { const r = ${rows}.find((one) => one.querySelector('.item-row-rest') \
  && one.querySelector('.item-row-lead')); const s = (c) => getComputedStyle(r.querySelector(c)); \
  const head = s('.item-row-head'), lead = s('.item-row-lead'), rest = s('.item-row-rest'); return head.fontSize === '13px' \
  && ${near}(${box}(r.querySelector('.item-row-head')).height, parseFloat(head.lineHeight)) && s('.item-row-name').color === s('.item-row-time').color \
  && lead.fontSize === '15px' && lead.fontWeight === '600' && lead.lineHeight === '22px' && rest.fontSize === '15px' && rest.fontWeight === '400' \
  && rest.lineHeight === '22px' && lead.color === ${color}('--c-text') && rest.color === ${color}('--c-text-soft') && rest.color !== lead.color; })()"
check "那句最多两行；接着的话有图两行、没图三行（防：一条占半屏，一屏看不到几条）" "${rows}.every((r) => { const lead = r.querySelector('.item-row-lead'), \
  rest = r.querySelector('.item-row-rest'), pictured = !!r.querySelector('.tw-media'); return (!lead || ${box}(lead).height <= 44.5) && (!rest \
  || ${box}(rest).height <= (pictured ? 44.5 : 66.5)); }) && ${rows}.some((r) => r.querySelector('.item-row-rest'))"
check "列表里不写互动数、不写 @账号、没有「显示更多」；名字悬停看得到 @账号（都在详情里，防：又堆回来）" "${rows}.every((r) => !r.querySelector('.tw-stat, .item-row-author, .item-row-more') \
  && r.querySelector('.item-row-name').title === '@' + ${wire}(r).author_handle && !r.querySelector('.item-row-name').textContent.includes('@'))"
ab eval "window.__heights = JSON.stringify(${rows}.map((r) => ${box}(r).height))" >/dev/null
ab eval "window.__fakeShell.finishImages()" >/dev/null
expect "头像和缩略图下好了：不刷新就换上照片和图" "${rows}.every((r) => r.querySelector('.item-row-avatar img')) && ${pictures}.every((p) => p.querySelector('img'))"
check "下好前后每一行一样高（先按原图的宽高排好，下好了画面不跳）" "JSON.stringify(${rows}.map((r) => ${box}(r).height)) === window.__heights"
expect "第一次出现的图淡入（只变透明度，换内容的快慢）" "${pictures}.every((p) => p.dataset.phase === 'fading' || p.dataset.phase === 'shown') && ${pictures}.some((p) => p.dataset.phase === 'fading' && getComputedStyle(p.querySelector('img')).transitionProperty === 'opacity')"

# —— 通栏直角：灰底铺到这一栏两边，条和条之间一条细线（用户 2026-12-22：「用分隔线分开，不要搞圆角的鼠标经过状态。用直角」）
ab eval "(() => { const f = window.__fakeShell, pic = (n, w, h) => ({ kind: 'image', width: w, height: h, thumb: f.picture(n, w, h) });
  const add = (key, lead, media, wire = {}) => {
    const who = key.replace(/_/g, '');
    window[key] = f.add({ authorHandle: who, lead, wire: { author_name: who, media, stats: null, ...wire } });
  };
  add('__wide', '一张横图', [pic(1, 1600, 900)]);
  add('__tall', '一张手机长截图', [pic(3, 900, 2400)], { avatar: f.picture(9, 120, 120) });
  add('__phones', '两张手机截图', [pic(4, 1080, 2340), pic(5, 1080, 2340)]);
  add('__squares', '两张方图', [pic(6, 1000, 1000), pic(7, 1000, 1000)]);
  add('__lands', '四张横图', [1, 2, 3, 4].map((n) => pic(n, 1600, 900)));
  add('__gif', '动图', [{ kind: 'clip', width: 720, height: 720, thumb: f.picture(5, 720, 720) }, { kind: 'clip', width: 720, height: 720, thumb: null }]);
  add('__long', '第一句话就是最要紧的那句。\\n\\n' + '后面接着一大段话。'.repeat(60) + '\\n\\nhttps://example.com/a https://www.example.com/b/', [],
    { author_name: '长文作者 with a very long display name that cannot fit in one row at all, not even close to it' });
  const sc = ${scroller}; sc.scrollTop = 0; return true; })()" >/dev/null
expect "新存的七条出现在最上面" "${rows}[0]?.dataset.itemId === String(window.__long) && !!${row}(window.__lands)"
check "名字太长从后面省略，时间完整、不被挤掉" "(() => { const r = ${row}(window.__long), name = r.querySelector('.item-row-name'), \
  t = r.querySelector('.item-row-time'); return name.scrollWidth > name.clientWidth && getComputedStyle(name).textOverflow === 'ellipsis' \
  && t.textContent === '刚刚' && ${near}(${box}(t).right, ${box}(r.querySelector('.item-row-body')).right); })()"
check "没有配图的长文：那句单独半粗，接着的话正好三行收住，网址不混在话里、单独一行写短的，写着一共几个" "(() => { const r = ${row}(window.__long), rest = r.querySelector('.item-row-rest'); \
  return r.querySelector('.item-row-lead').textContent.startsWith('第一句话就是最要紧的那句') && ${near}(${box}(rest).height, 66) \
  && rest.scrollHeight > rest.clientHeight && !rest.textContent.includes('http') && r.querySelector('.item-row-link').textContent === 'example.com/a' \
  && r.querySelector('.item-row-links-more').textContent === '等 2 个链接'; })()"
# 开着详情时右边一直到竖线
flat="((r) => { const at = ${box}(${scroller}), line = document.querySelector('.win').dataset.detail === 'split' \
  ? document.querySelector('.divider') : null, pane = { left: at.left, right: line \
  ? ${box}(line).left + ${box}(line).width / 2 : at.right }, b = getComputedStyle(r, '::before'), rb = ${box}(r); \
  return { radius: b.borderTopLeftRadius, bg: b.backgroundColor, left: rb.left + parseFloat(b.left) - pane.left, \
  right: pane.right - rb.right + parseFloat(b.right) }; })"
check "每一条是直角的，灰底铺到这一栏的左右两边（防：又变回圆角块，或者缩在中间）" "[window.__long, window.__gif].every((id) => { const f = ${flat}(${row}(id)); return f.radius === '0px' \
  && ${near}(f.left, 0) && ${near}(f.right, 0); }) || JSON.stringify(${flat}(${row}(window.__long)))"
check "条和条紧挨着、中间不留缝" "${rows}.slice(0, 5).every((r, i, all) => !i || ${near}(${box}(r).top, ${box}(all[i - 1]).bottom))"

# —— 图：都在字下面、左右占满
fills="((id) => { const r = ${row}(id), b = ${box}(r.querySelector('.item-row-body')), c = [...r.querySelectorAll('.tw-media-cell')].map(${box}); \
  return ${near}(c[0].left, b.left) && ${near}(c.at(-1).right, b.right) && c.every((one) => ${near}(one.top, c[0].top) && ${near}(one.height, c[0].height)); })"
ab eval "${row}(window.__squares).scrollIntoView({ block: 'center' })" >/dev/null
expect "几条有图的都画出来了" "[window.__phones, window.__squares, window.__lands].every((id) => ${row}(id)?.querySelector('.tw-media'))"
check "两张方图、两张手机截图：并排一样高，左右正好占满，中间隔 4（用户：两张、三张都要占满整个宽度）" "[window.__squares, \
  window.__phones].every((id) => { const c = [...${row}(id).querySelectorAll('.tw-media-cell')].map(${box}); \
  return ${row}(id).querySelector('.tw-media').dataset.wall === 'row' && ${fills}(id) && ${near}(c[1].left - c[0].right, ${px}('--sp-4')); })"
check "图在字的下面，不和字并排" "[window.__squares, window.__phones, window.__lands].every((id) => { const r = ${row}(id); \
  return ${box}(r.querySelector('.tw-media')).top >= ${box}(r.querySelector('.item-row-lead')).bottom; })"
ab eval "${row}(window.__tall)?.scrollIntoView({ block: 'center' }) ?? (${scroller}.scrollTop += 600)" >/dev/null
expect "单张的两条画出来了" "!!${row}(window.__tall) && !!${row}(window.__wide)"
check "单张横图：照原图比例铺满；单张长截图：铺满，裁到方，留上面那段（不裁到只剩中间）" "(() => { const a = ${box}(${row}(window.__wide).querySelector('.tw-media')), \
  t = ${row}(window.__tall).querySelector('.tw-media'), b = ${box}(t); return ${fills}(window.__wide) && ${fills}(window.__tall) \
  && Math.abs(a.width / a.height - 16 / 9) < 0.01 && Math.abs(b.width / b.height - 1) < 0.01 \
  && getComputedStyle(t.querySelector('img')).objectPosition === '50% ' + getComputedStyle(document.documentElement).getPropertyValue('--crop-y').trim(); })()"
check "每张图各自圆角、各有一圈极细的边" "[...${row}(window.__wide).querySelectorAll('.tw-media-cell')].every((c) => \
  getComputedStyle(c).borderRadius === getComputedStyle(document.documentElement).getPropertyValue('--r-float').trim() \
  && getComputedStyle(c, '::after').boxShadow !== 'none')"
ab eval "${row}(window.__gif)?.scrollIntoView({ block: 'center' }) ?? (${scroller}.scrollTop = 0)" >/dev/null
expect "动图左下角写 GIF（离图边 8）；缩略图还没做好的那张也写" "(() => { const cells = [...(${row}(window.__gif)?.querySelectorAll('.tw-media-cell') ?? [])]; \
  return cells.length === 2 && cells.every((c) => { const b = c.querySelector('.tw-media-badge'); return b?.textContent === 'GIF' \
  && ${near}(${box}(b).left - ${box}(c).left, ${px}('--sp-8')) && ${near}(${box}(c).bottom - ${box}(b).bottom, ${px}('--sp-8')); }); })()"

# —— 左右滑（用户 2026-12-22：「鼠标放上去先出现一个向右滑动的箭头，滑过去了才显示左右两个，然后滑到底后出现一个单独的向左的箭头」）
ab eval "${row}(window.__lands)?.scrollIntoView({ block: 'center' })" >/dev/null
slide="${row}(window.__lands).querySelector('.tw-slide')"
arrows="[...${slide}.querySelectorAll('.tw-slide-go')].filter((b) => getComputedStyle(b).opacity === '1').map((b) => b.dataset.way).join()"
strip="${slide}.querySelector('.tw-slide-strip')"
expect "四张横图：左右滑，第一张和字对齐，右边露出下一张的一截" "(() => { const s = ${slide}; if (!s) return false; \
  const b = ${box}(${row}(window.__lands).querySelector('.item-row-body')), c = [...s.querySelectorAll('.tw-media-cell')].map(${box}); \
  return c.length === 4 && ${near}(c[0].left, b.left) && c[0].right < b.right && c[1].left < b.right \
  && c.every((one) => ${near}(one.height, c[0].height)); })()"
ab mouse move 4 4 >/dev/null
expect "鼠标不在图上：没有箭头" "${arrows} === ''"
ab hover ".item-row[data-item-id=\"$(ab eval 'window.__lands')\"] .tw-slide" >/dev/null
expect "鼠标放到图上：只有一颗向右的" "${arrows} === 'on'"
ab eval "window.__opened = document.querySelector('.item-row[data-selected]')?.dataset.itemId ?? ''; ${slide}.querySelector('[data-way=on]').click()" >/dev/null
expect "点向右的：滑到第二张、停在和字对齐的位置，这时左右两颗都有，不打开详情" "${arrows} === 'back,on' && ${near}(${box}(${slide}.querySelectorAll('.tw-media-cell')[1]).left, \
  ${box}(${row}(window.__lands).querySelector('.item-row-body')).left) \
  && (document.querySelector('.item-row[data-selected]')?.dataset.itemId ?? '') === window.__opened"
ab eval "${strip}.scrollTo({ left: 99999 })" >/dev/null
expect "滑到底：只剩一颗向左的，最后一张的右边和字的右边对齐" "${arrows} === 'back' && ${near}(${box}(${slide}.querySelectorAll('.tw-media-cell')[3]).right, \
  ${box}(${row}(window.__lands).querySelector('.item-row-body')).right)"
ab eval "${strip}.scrollTo({ left: 0 })" >/dev/null
expect "滑回开头：又只有向右的" "${arrows} === 'on'"

# —— 指到这一条：分类、时间换成标星、放进分类、「更多」
acts="((id) => { const a = ${row}(id).querySelector('.item-row-acts'); return getComputedStyle(a).opacity === '1' \
  ? [...a.querySelectorAll('button')].map((b) => b.dataset.act ?? 'more').join() : ''; })"
check "指到这一条：右上角的时间让开，换成标星、放进分类、更多，行高不变" "${acts}(window.__lands) === 'star,cat,more' \
  && getComputedStyle(${row}(window.__lands).querySelector('.item-row-facts')).visibility === 'hidden'"
check "最右那颗图标看得见的笔画，右边和图的右边对齐（防：按钮往里缩，边不齐）" \
  "${near}(Math.max(...[...${row}(window.__lands).querySelectorAll('.item-row-menu svg *')].map((el) => ${box}(el).right)), \
  ${box}(${row}(window.__lands).querySelector('.item-row-body')).right)"
ab mouse move 4 4 >/dev/null
expect "鼠标走开：按钮收起，时间回来" "${acts}(window.__lands) === '' && getComputedStyle(${row}(window.__lands).querySelector('.item-row-facts')).visibility === 'visible'"

ab eval "(() => { const sc = ${scroller}; sc.scrollTop = sc.scrollHeight; return true; })()" >/dev/null
expect "滚到最底下：最上面那几条不画了" "!${row}(window.__long)"
ab eval "(() => { const sc = ${scroller}; sc.scrollTop = 0; return true; })()" >/dev/null
expect "滚回来：出现过的图直接画出来，不再淡入" "${row}(window.__gif)?.querySelector('.tw-media .picture')?.dataset.phase === 'shown'"
# —— 只存了链接、待补全的（第 24 张）：一条认得账号，一条链接里没有账号
ab eval "(() => { const f = window.__fakeShell;
  window.__nobody = f.add({ authorHandle: '', lead: 'https://x.com/i/status/1856', wire: { author_name: '', url: 'https://x.com/i/status/1856', needs_completion: true } });
  window.__pending = f.add({ authorHandle: 'amu_tools', lead: 'https://x.com/amu_tools/status/1855', wire: { needs_completion: true } });
  return true; })()" >/dev/null
expect "待补全的两条出现在最上面" "${rows}[0]?.dataset.itemId === String(window.__pending) && ${rows}[1]?.dataset.itemId === String(window.__nobody)"
check "待补全：正文的位置写一句浅色说明（和发布时间同一种次要文字色），不画存着的那个链接、配图、互动数" "[window.__pending, window.__nobody].every((id) => { const r = ${row}(id); \
  const p = r.querySelector('.item-row-pending'); return p?.textContent.startsWith('待补全：') && !r.textContent.includes('https://') \
  && getComputedStyle(p).color === getComputedStyle(r.querySelector('.item-row-time')).color && getComputedStyle(p).color !== ${color}('--c-text-soft') \
  && !r.querySelector('.tw-media') && !r.querySelector('.item-row-acts'); })"
check "认得账号：那个人的单字头像，名字那一行只写一次 @账号" "(() => { const r = ${row}(window.__pending); \
  return r.querySelector('.item-row-avatar').classList.contains('avatar-mono') && r.querySelector('.item-row-avatar').textContent === 'A' \
  && r.querySelector('.item-row-name').textContent === '@amu_tools' ; })()"
check "链接里没有账号：头像的位置放方一点的浅灰链接图标块（40，和人的圆头像分开），名字那一行写「X 推文」" "(() => { const r = ${row}(window.__nobody); const a = r.querySelector('.item-row-avatar'); const s = getComputedStyle(a); return a.classList.contains('avatar-icon') && a.querySelector('.icon') && ${box}(a).width === ${px}('--avatar-md') && s.borderRadius !== getComputedStyle(document.documentElement).getPropertyValue('--r-full').trim() && parseFloat(s.borderRadius) > 0 && s.backgroundColor === ${color}('--c-fill') && r.querySelector('.item-row-name').textContent === 'X 推文'; })()"
check "「打开原帖」是强调色的链接、指着原帖，和字左边对齐" "[window.__pending, window.__nobody].every((id) => { const r = ${row}(id); \
  const a = r.querySelector('a.item-row-open'); return a && a.textContent === '打开原帖' && a.getAttribute('href') === ${wire}(r).url \
  && getComputedStyle(a).color === ${color}('--c-accent') && ${near}(${box}(a).left, ${box}(r.querySelector('.item-row-body')).left); })"
ab eval "window.__stopNav = (e) => e.preventDefault(); window.addEventListener('click', window.__stopNav, true); window.__selectedBefore = document.querySelector('.item-row[data-selected]'); ${row}(window.__nobody).querySelector('a.item-row-open').click(); true" >/dev/null
sleep 0.5
check "点「打开原帖」只交给浏览器打开，不顺带选中这一行、不打开详情（等画完再看）" "(() => { window.removeEventListener('click', window.__stopNav, true); return location.pathname.endsWith('/index.html') && document.querySelector('.item-row[data-selected]') === window.__selectedBefore && !${row}(window.__nobody).hasAttribute('data-selected'); })()"
ab eval "${row}(window.__pending).click(); true" >/dev/null
expect "选中待补全的那条：详情里也写那一句说明，不写存着的链接" "(() => { const t = document.querySelector('.tweet-detail-text'); return ${row}(window.__pending).hasAttribute('data-selected') && t?.classList.contains('tweet-detail-pending') && t.textContent === ${row}(window.__pending).querySelector('.item-row-pending').textContent && document.querySelector('.tweet-detail-author').textContent === '@amu_tools'; })()"
ab eval "window.__pendingTop = ${box}(${row}(window.__pending)).top; window.__fakeShell.complete(window.__pending, { author_name: '工具箱阿木', avatar: window.__fakeShell.picture(2, 120, 120), lead: '补全以后的正文', stats: { replies: 3, reposts: 1, likes: 20, views: 1200 } }); true" >/dev/null
expect "插件又存了一次：不刷新就原地变回普通推文（名字、正文、按钮），还在原来的位置、还选着" "(() => { const r = ${row}(window.__pending); return r && !r.querySelector('.item-row-pending') \
  && r.querySelector('.item-row-name').textContent === '工具箱阿木' && r.querySelector('.item-row-lead').textContent === '补全以后的正文' \
  && r.querySelector('.item-row-acts') && r.hasAttribute('data-selected') && Math.abs(${box}(r).top - window.__pendingTop) < 0.5; })()"
expect "详情也换成补全以后的全文" "document.querySelector('.tweet-detail-text')?.textContent === '补全以后的正文' && !document.querySelector('.tweet-detail-pending')"
check "另一条还待补全，不受影响" "!!${row}(window.__nobody).querySelector('.item-row-pending')"

# —— 列表拖到最窄、窗口放到很宽：图照样占满，灰底照样到边
ab eval "(() => { ${scroller}.scrollTop = 0; return true; })()" >/dev/null
# 窗口放到 1440：侧栏开着、最窄就是 list-min-w（1280 时侧栏收着，Home 先到收着时那个最窄，侧栏随后又开出来）；量完摆回 1280×800、列表回到默认宽
ab set viewport 1440 900 >/dev/null
expect "1440 宽：侧栏开着、开着详情" "document.querySelector('.win')?.dataset.sidebar === 'open' && document.querySelector('.win')?.dataset.detail === 'split'"
ab eval "document.querySelector('.divider').focus()" >/dev/null
ab press Home >/dev/null
narrow="(() => { const d = document.querySelector('.divider'), w = ${box}(document.querySelector('.list-pane')).width; \
  return w === ${px}('--list-min-w') || JSON.stringify({ list: w, now: d?.getAttribute('aria-valuenow'), min: d?.getAttribute('aria-valuemin'), \
  focus: document.activeElement?.className, detail: document.querySelector('.win')?.dataset.detail }); })()"
expect "按 Home：列表到最窄 list-min-w" "$narrow"
edges="${rows}.every((r) => { const b = ${box}(r.querySelector('.item-row-body')), f = ${flat}(r), \
  c = [...r.querySelectorAll('.tw-media[data-wall] > .tw-media-cell')].map(${box}); return ${near}(f.left, 0) && ${near}(f.right, 0) \
  && b.right <= ${box}(r).right && (!c.length || (${near}(c[0].left, b.left) && ${near}(c.at(-1).right, b.right))); })"
check "最窄时：灰底照样到两边，图照样占满（防：窄了又偏心）" "$edges"
ab press Enter >/dev/null
ab eval "document.querySelector('.item-row').focus()" >/dev/null
ab press Escape >/dev/null
ab set viewport 1700 900 >/dev/null
expect "窗口很宽、没开详情：收成居中一栏，左右一样空，灰底到这一栏的边，两边各一条竖线" "document.querySelector('.win').dataset.detail !== 'split' \
  && (() => { const l = document.querySelector('.post-list'), b = ${box}(l), p = ${box}(${scroller}), r = getComputedStyle(${rows}[0], '::before'); \
  return ${near}(b.left - p.left, p.right - b.right) && b.left - p.left > 40 && parseFloat(r.left) + ${box}(${rows}[0]).left - b.left < 0.6 \
  && getComputedStyle(l).boxShadow !== 'none'; })()"
ab set viewport 1280 800 >/dev/null
no_page_errors "X 列表每一行的样子"
