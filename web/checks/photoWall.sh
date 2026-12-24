# 网页检查：拖进来的图片那一栏（图片页第 01 张；browserCheck.sh 拼进来跑，用 browserCheck.sh 里的 open_shell 和 $S）。
# 图片墙：每行一样高、左右顶到边、缝都是 16，图不变形；平时只有图没有字，指到了才有名字和日期；调大调小每张滑过去、连按不跳；
# 搜索结果里名字一直露着；几千张只画看得见的那些，跨月的标题停在工具栏下面。点开一张以后的在 photoOpen.sh。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all&photos=40"
ab eval "$(cat $here/photoHelpers.js)" >/dev/null
P=window.__pw
ab eval "$S.\$('.sb-nav [data-source=\"image\"]').click()" >/dev/null
expect "侧栏「图片」点进去是图片墙，图上没有标题、作者那两行（防：照图文卡片画）" \
  "$P.cards().length > 4 && !$S.\$('.photo-tile .card-title, .photo-tile .card-meta') || String($P.cards().length)"
expect "一般的图不变形、几乎不裁" "$P.bent().length === 0 || $P.bent().join('、')"

expect "进来就是整面墙，不自己打开第一张；每行一样高、左右顶到边一样宽、缝都是 16、全是整数点（防：右边参差、上下两行错半个点）" \
  "(() => { const wall = $P.box($S.\$('.row-wall-inner')); \
    return $S.detail() === 'none' && $P.still() && $P.lines().length > 2 && $P.crooked().length === 0 \
      && innerWidth - wall.right === $S.px('--row-x') && wall.w > 1000 || JSON.stringify([$S.detail(), $P.crooked(), wall]); })()"
expect "特别扁的自己占一整行" "(() => { const wide = $P.cards().find((card) => $P.item(card).lead.startsWith('全景长卷')); if (!wide) return '没画出来'; \
  const b = $P.box(wide), wall = $P.box($S.\$('.row-wall-inner')); return b.w === wall.w && b.h > 100 || JSON.stringify(b); })()"
expect "左下角写 GIF、长图，别的不写" "$P.cards().every((card) => { const tag = card.querySelector('.photo-kind')?.textContent ?? '', lead = $P.item(card).lead; \
  return tag === (lead.startsWith('转圈动图') ? 'GIF' : lead.startsWith('整页长截图') ? '长图' : ''); })"
expect "右上角和别的图墙同一套：标星、放进分类、更多平时藏着，标过星的角上一颗小金星（防：图片墙只有一颗星，放进分类要绕到右键）" "$P.cards().every((card) => { \
  const acts = card.querySelector('.card-acts'), starred = $P.item(card).starred, star = !!card.querySelector('.card-star'); \
  const said = [...acts.querySelectorAll('.row-button')].map((one) => one.getAttribute('aria-label')).join('|'); \
  return getComputedStyle(acts).opacity === '0' && star === starred && said === (starred ? '取消标星' : '标星') + '|放进分类|更多'; })"
expect "平时图上没有字" "$P.cards().every((card) => getComputedStyle(card.querySelector('.photo-note')).opacity === '0')"
at=$(ab eval "(() => { const b = $P.box($P.cards()[1]); return Math.round(b.x + b.w / 2) + ' ' + Math.round(b.y + b.h / 2); })()")
ab mouse move ${=at//\"/} >/dev/null
expect "指到一张：底下淡淡写出名字和日期，只有这一张有" "(() => { const on = $P.cards().filter((card) => getComputedStyle(card.querySelector('.photo-note')).opacity === '1'); \
  const said = (el) => on[0].querySelector('.photo-note ' + el).textContent; \
  return on.length === 1 && on[0] === $P.cards()[1] && said('b') === $P.item(on[0]).lead && /日|今天|昨天|刚刚|前/.test(said('span')) \
    || on.map((card) => card.querySelector('.photo-note').textContent).join('、'); })()"

# —— 调大小：⌘+ ⌘- ⌘0、滑块是同一份
ab eval "(async () => { $P.was = $P.tall(); $P.zoom('Equal'); await $P.frame(); $P.slid = $P.slides().length; })()" >/dev/null
expect "⌘+ 大一档：每张滑到新的大小，不是一下子跳过去" "$P.slid > 3 && $P.still() && $P.tall() > $P.was * 1.15 && $P.crooked().length === 0 \
  || JSON.stringify([$P.slid, $P.was, $P.tall(), $P.crooked()])"
# 滑到一半停住再按一下：第二下要从眼前看得见的位置起步
ab eval "(async () => { $P.zoom('Minus'); await $P.frame(); \
  for (const one of $P.slides()) { one.currentTime = 120; one.playbackRate = 0; } \
  const card = $P.cards()[1], a = $P.box(card); $P.zoom('Minus'); await $P.frame(); \
  for (const one of $P.slides()) { one.playbackRate = 0; one.currentTime = 0; } \
  const b = $P.box(card); $P.jump = Math.max(...['x', 'y', 'w', 'h'].map((k) => Math.abs(a[k] - b[k]))); $P.half = $P.slides().length; \
  for (const one of $P.slides()) { one.playbackRate = 1; one.finish(); } })()" >/dev/null
expect "连按两下 ⌘-：第二下从眼前的位置接着滑，不先跳一下" "$P.half > 3 && $P.jump < 2 && $P.still() && $P.tall() < $P.was || JSON.stringify([$P.half, $P.jump, $P.tall()])"
ab eval "$P.zoom('Digit0')" >/dev/null
expect "⌘0 回到自动挑的那一档" "$P.still() && $P.tall() === $P.was || String($P.tall())"
ab eval "(() => { for (let i = 0; i < 9; i++) $P.zoom('Minus'); })()" >/dev/null
expect "调到最小：小图标那颗变灰；放得下的全景图和别的排在一起，不再一条横在那儿（防：别的都小了，它最抢眼）" \
  "(() => { const wide = $P.cards().find((card) => $P.item(card).lead.startsWith('全景长卷')); \
    return $P.still() && $S.\$('.photo-size [aria-label=\"调小\"]').disabled && $P.crooked().length === 0 && $P.box(wide).w < $P.box($S.\$('.row-wall-inner')).w \
      || JSON.stringify([$P.crooked(), $P.box(wide)]); })()"
expect "小格子放不下三颗按钮：只留标星" "(() => { const tight = $P.cards().find((card) => card.querySelector('[data-tight]')); if (!tight) return '没有小格子'; \
  const seen = [...tight.querySelectorAll('.card-acts > *')].filter((one) => one.getBoundingClientRect().width > 0); \
  return seen.length === 1 || String(seen.length); })()"
ab eval "$S.\$('.photo-size [aria-label=\"调大\"]').click()" >/dev/null
expect "点工具栏的大图标也是大一档，滑块跟着走" "$P.still() && $S.\$('.photo-size input').getAttribute('aria-valuetext').startsWith('第 2 档') \
  || $S.\$('.photo-size input')?.getAttribute('aria-valuetext')"
ab eval "$P.zoom('Digit0')" >/dev/null

# —— 侧栏一收，墙一次滑到位
expect "侧栏收起前墙停稳了" "$P.still() && $P.tall() === $P.was"
ab eval "(async () => { $S.\$('[aria-label=\"隐藏侧栏\"]').click(); await $P.frame(); $P.slid = $P.slides().length; })()" >/dev/null
expect "收起侧栏：图一次滑到位，停下来左右离窗口边一样宽（防：等侧栏停了再抖一下；左边比右边宽出一截）" \
  "(() => { const wall = $P.box($S.\$('.row-wall-inner')), even = wall.x === $S.px('--row-x') && innerWidth - wall.right === wall.x; \
    return $P.slid > 3 && $P.still() && even && $P.crooked().length === 0 \
    || JSON.stringify([$P.slid, wall, $P.crooked()]); })()"
ab eval "$S.\$('[aria-label=\"显示侧栏\"]').click()" >/dev/null

# —— 几千张
open_shell "?sources=all&photos=3000"
ab eval "$S.\$('.sb-nav [data-source=\"image\"]').click()" >/dev/null
expect "三千张：页面上只有看得见的那些（防：全画出来，滚起来卡）" \
  "(() => { const n = $S.\$\$('.photo-tile').length; return n > 4 && n < 80 || String(n); })()"
ab eval "(() => { const second = $S.\$\$('.row-wall-sec')[1]; \
  $S.\$('.list-pane .scroller').scrollTop += second.getBoundingClientRect().top + 400; })()" >/dev/null
expect "滚到第二个月里：它的标题停在工具栏下沿，只有这一个停着（防：停住的认成了别的月）" \
  "(() => { const stuck = $S.\$\$('.row-wall-head[data-stuck]'), heads = $S.\$\$('.row-wall-head'); \
    const bar = parseFloat(getComputedStyle($S.\$('.list-pane .scroller')).paddingTop); \
    return stuck.length === 1 && stuck[0] === heads[1] && stuck[0].getBoundingClientRect().top === bar \
      || JSON.stringify(stuck.map((one) => [one.textContent, one.getBoundingClientRect().top])); })()"
ab eval "(() => { const s = $S.\$('.list-pane .scroller'); s.scrollTop = s.scrollHeight; })()" >/dev/null
expect "滚到最底：最后那几张画出来，还是只有那么些" \
  "(() => { const n = $S.\$\$('.photo-tile').length; const last = $S.\$\$('.photo-tile').some((c) => Number(c.getAttribute('aria-posinset')) === 3000); \
    return last && n < 80 || JSON.stringify([n, last]); })()"
# 跳到底的同一下墙又重画一回（点第一张的星）：滚动事件还没报上来，墙不能照跳之前记的那张钉回去（CI 上这样停在过顶上）
ab eval "$S.\$('.list-pane .scroller').scrollTop = 0" >/dev/null
expect "滚回最顶：第一张画出来" "$S.\$\$('.photo-tile').some((c) => c.getAttribute('aria-posinset') === '1')"
ab eval "(() => { const s = $S.\$('.list-pane .scroller'), star = $S.\$('.photo-tile .card-acts .row-button'); \
  s.scrollTop = s.scrollHeight; star.click(); })()" >/dev/null
expect "跳到底的同时墙重画一回：停在底下，不被拽回顶上（防：按跳之前记的位置钉回去）" \
  "$S.\$\$('.photo-tile').some((c) => c.getAttribute('aria-posinset') === '3000') || String($S.\$('.list-pane .scroller').scrollTop)"

# —— 图很少、搜索
open_shell "?sources=all&photos=7"
ab eval "$S.\$('.sb-nav [data-source=\"image\"]').click()" >/dev/null
expect "只有几张：不分月，每行照样顶到边" \
  "$S.\$\$('.photo-tile').length === 7 && !$S.\$('.row-wall-head') || String($S.\$\$('.photo-tile').length)"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyF', key: 'f', metaKey: true, bubbles: true }))" >/dev/null
expect "⌘F：在图片里搜，光标在输入框里" "document.activeElement?.tagName === 'INPUT'"
ab keyboard type "灯塔" >/dev/null
ab press Enter >/dev/null
expect "搜索结果：名字一直露着，搜到的词标黄，不用指上去（防：一排图不知道哪张对）" \
  "(() => { const cards = $S.\$\$('.photo-tile'), note = cards[0]?.querySelector('.photo-note'); \
    return cards.length === 1 && getComputedStyle(note).opacity === '1' && note.querySelector('mark')?.textContent === '灯塔' \
      || JSON.stringify([cards.length, note?.innerHTML]); })()"
no_page_errors "图片墙"
