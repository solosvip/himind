# 网页检查：图片墙上点开一张（图片页第 01 张；browserCheck.sh 拼进来跑，用 open_shell、$S 和 photoHelpers.js 的 $P）。
# 图从墙上那一格长大占满这一栏，缩回去正好落回那一格，半路改主意不跳；← → 换着看、到头顶一下、按住不攒下一堆；
# 长截图往下滚、特别扁的往右划；铺满窗口、右键菜单、两边的圆钮；离开再回来还开着。
P=window.__pw
# 开好图片墙。$1 是页面参数
open_photo_wall() {
  ab set viewport 1440 900 >/dev/null
  open_shell "$1"
  ab eval "$(cat $here/photoHelpers.js)" >/dev/null
  ab eval "$S.\$('.sb-nav [data-source=\"image\"]').click()" >/dev/null
  expect "图片墙画好、停稳了（检查自己的准备）" "$P.cards().length > 4 && $P.still() && $S.detail() === 'none'"
}

if section 1 长大和缩回; then
open_photo_wall "?sources=all&photos=40"
# —— 长大：头一帧就在墙上那一格的位置
ab eval "(async () => { const card = $P.cards()[4]; $P.id = card.dataset.itemId; $P.from = $P.box($P.cell($P.id)); card.click(); await $P.frame(); \
  $P.freeze(0); $P.start = $P.apart($P.box($P.big()), $P.from); $P.blank = getComputedStyle($P.cell($P.id)).visibility; \
  $P.freeze(120); $P.mid = $P.box($P.big()); $P.thaw(); })()" >/dev/null
expect "点一张：图从墙上那一格长出来，那一格空着（防：从别处冒出来；同一张图看得见两份）" \
  "$P.start < 1.5 && $P.blank === 'hidden' && $P.mid.w > $P.from.w * 1.2 || JSON.stringify([$P.start, $P.blank, $P.mid, $P.from])"
expect "长大以后：不裁、停在正中，上面让开工具栏、底下让开那一条；墙藏起来，侧栏照旧开着" \
  "(() => { if (!$P.open()) return '没停稳'; const b = $P.box($P.big()), m = $P.item($P.cards()[4]).media[0]; \
    const bar = $P.box($S.\$('.detail-body .tb')), foot = $P.box($S.\$('.pane-foot')); \
    const left = $P.box($S.\$('.sb')).right; const gaps = [b.x - left - 16 - 28, innerWidth - 28 - b.right]; \
    return Math.abs(b.w / b.h / (m.width / m.height) - 1) < 0.01 && Math.abs(gaps[0] - gaps[1]) < 1 && b.y > bar.bottom && b.bottom < foot.y \
      && getComputedStyle($S.\$('.list-pane')).visibility === 'hidden' && document.querySelector('.win').dataset.sidebar === 'open' \
      || JSON.stringify([b, gaps, bar, foot]); })()"
expect "工具栏写第几张；最底下写名字、原图多大、哪天收的，右边还是分类、为什么收和那几颗按钮" \
  "$P.said() === '5 / 40' && $P.name() === $P.item($P.cards()[4]).lead && /^\\d+ × \\d+\$/.test($S.\$('.photo-facts > span')?.textContent) \
    && !!$S.\$('.pane-foot [data-act=\"cat\"]') && !!$S.\$('.pane-foot [data-act=\"kb\"]') || JSON.stringify([$P.said(), $S.\$('.photo-facts')?.textContent])"
# —— 缩到一半又点它；再缩到底
ab eval "(async () => { $P.press('Escape'); await $P.frame(); await $P.frame(); $P.freeze(150); const a = $P.box($P.big('home')); \
  $P.cards()[4].click(); await $P.frame(); $P.freeze(0); $P.turn = $P.apart(a, $P.box($P.big())); \
  $P.count = $S.\$\$('.photo-big').length; $P.thaw(); })()" >/dev/null
expect "Esc 缩回去，缩到一半又点它：从眼前的位置接着长大，还是同一张（防：先跳回墙上再长、叠出两张）" \
  "$P.turn < 2 && $P.count === 1 && $P.open() || JSON.stringify([$P.turn, $P.count])"
ab eval "(async () => { $P.press('Escape'); await $P.frame(); await $P.frame(); $P.freeze('end'); await $P.frame(); \
  $P.land = $P.apart($P.box($P.big('home')), $P.box($P.cell($P.id))); $P.thaw(); })()" >/dev/null
expect "缩到底正好落在墙上那一格，那一格露出来，灰块还在它上面（防：差几个点，落下来抖一下）" \
  "$P.land < 1.5 && $P.shut() && $P.chosen() === 4 && getComputedStyle($P.cell($P.id)).visibility === 'visible' || JSON.stringify([$P.land, $P.chosen()])"
# —— 缩到一半点了别的
ab eval "(async () => { $P.cards()[4].click(); })()" >/dev/null
expect "再点开（检查自己的准备）" "$P.open()"
ab eval "(async () => { $P.press('Space', ' '); await $P.frame(); await $P.frame(); $P.freeze(150); $P.cards()[0].click(); await $P.frame(); \
  $P.both = [$P.big('home')?.querySelector('.photo-sharp')?.alt, $P.big()?.querySelector('.photo-sharp')?.alt]; $P.thaw(); })()" >/dev/null
expect "空格缩回去，缩到一半点了另一张：那一张自己缩完，新的一张长大" \
  "$P.both[0] === $P.item($P.cards()[4]).lead && $P.both[1] === $P.item($P.cards()[0]).lead \
    && $P.open() && $P.said() === '1 / 40' || JSON.stringify([$P.both, $P.said()])"
# —— 铺满窗口；铺满着直接关
ab eval "$S.\$('.cap-full').click()" >/dev/null
expect "铺满窗口：侧栏让开，图在窗口正中" "(() => { const b = $P.box($P.big()); \
  return $P.open() && !$S.animating() && document.querySelector('.win').dataset.sidebar === 'closed' && Math.abs(b.x - (innerWidth - b.right)) < 1.5 \
    && $S.\$('.cap-full').getAttribute('aria-label') === '退出铺满' || JSON.stringify([b, innerWidth]); })()"
ab press Escape >/dev/null
expect "Esc 先退出铺满，图还开着" "$P.open() && document.querySelector('.win').dataset.sidebar === 'open' && $S.\$('.cap-full').getAttribute('aria-label') === '铺满窗口'"
ab eval "$S.\$('.cap-full').click()" >/dev/null
expect "再铺满（检查自己的准备）" "$P.open() && !$S.animating() && document.querySelector('.win').dataset.sidebar === 'closed'"
ab eval "(async () => { const id = $P.cards()[0].dataset.itemId; $S.\$('.detail-body [aria-label=\"关闭\"]').click(); $P.land = null; \
  for (let i = 0; i < 200; i++) { await $P.frame(); const one = $P.big('home'); if (!one && $P.land !== null) break; \
    if (one) $P.land = $P.apart($P.box(one), $P.box($P.cell(id))); } })()" >/dev/null
expect "铺满着点「关闭」：侧栏一边展开、图一边缩，还是正好落在那一格上（防：落在侧栏没展开时的位置）" "$P.land < 3 && $P.shut() || String($P.land)"
# —— 减少动态效果
ab set media light reduced-motion >/dev/null
ab eval "(async () => { $P.cards()[4].click(); await $P.frame(); \
  $P.moved = $P.flights().some((one) => one.effect.getKeyframes().some((k) => 'width' in k || 'transform' in k)); })()" >/dev/null
expect "系统开了「减少动态效果」：只淡入，不飞" "$P.moved === false && $P.open()"
ab eval "$P.press('Enter')" >/dev/null
expect "回车也是缩回去" "$P.shut()"
ab set media light no-preference >/dev/null
no_page_errors "图片墙：点开一张长大、缩回"
fi

if section 2 换着看; then
open_photo_wall "?sources=all&photos=40"
ab eval "$P.cards()[0].click()" >/dev/null
expect "点开第一张" "$P.open() && $P.said() === '1 / 40'"
ab eval "(async () => { $P.press('ArrowLeft'); await $P.frame(); $P.bump = $P.flights().length; })()" >/dev/null
expect "第一张再往前：顶一下，还是第一张（防：没反应，不知道到头了）" "$P.bump === 1 && $P.open() && $P.said() === '1 / 40' || JSON.stringify([$P.bump, $P.said()])"
ab press ArrowRight >/dev/null
expect "→ 到下一张：图、第几张、名字都换了" \
  "$P.open() && $P.said() === '2 / 40' && $P.name() === $P.item($P.cards()[1]).lead && $P.big().querySelector('.photo-sharp').alt === $P.name()"
ab eval "(async () => { $P.most = 0; for (let i = 0; i < 24; i++) { \
  $P.press('ArrowRight'); await $P.frame(); $P.most = Math.max($P.most, $S.\$\$('.photo-big').length); } })()" >/dev/null
expect "按住 → 一路过去：最多两张叠着，松开停在最后那张（防：十几张没放完的叠在一起，卡住）" \
  "$P.most <= 2 && $P.open() && $P.said() === '26 / 40' || JSON.stringify([$P.most, $P.said()])"
ab eval "(async () => { $P.id = $S.\$('.photo-tile[data-selected]').dataset.itemId; $P.press('Escape'); \
  await $P.frame(); await $P.frame(); await $P.frame(); $P.freeze('end'); await $P.frame(); \
  const wall = $P.box($S.\$('.list-pane')), at = $P.box($P.cell($P.id)); $P.land = $P.apart($P.box($P.big('home')), at); \
  $P.inside = at.y > 70 && at.bottom <= wall.bottom; $P.thaw(); })()" >/dev/null
expect "翻远了再缩回：墙先滚到那一张露着，图落在它上面（防：缩回到一开始点的那张、落到窗口外）" \
  "$P.land < 1.5 && $P.inside && $P.shut() || JSON.stringify([$P.land, $P.inside])"
# —— 长截图、特别扁的
ab eval "(async () => { $S.\$('.list-pane .scroller').scrollTop = 0; await $P.frame(); await $P.frame(); })()" >/dev/null
expect "滚回最顶，长截图画出来了" "$P.cards().some((card) => $P.item(card).lead.startsWith('整页长截图'))"
ab eval "$P.cards().find((card) => $P.item(card).lead.startsWith('整页长截图')).click()" >/dev/null
expect "长截图：照看得清字的宽，一屏放不下" \
  "$P.open() && $P.box($P.big()).w === 450 && $S.\$('.photo-view').scrollHeight > $S.\$('.photo-view').clientHeight * 2 \
    || JSON.stringify($P.box($P.big()))"
ab eval "$P.was = $P.said()" >/dev/null
ab press ArrowDown >/dev/null
expect "↓ 往下滚这一张，不是换到下一张" "$S.\$('.photo-view').scrollTop === 160 && $P.said() === $P.was || JSON.stringify([$S.\$('.photo-view').scrollTop, $P.said()])"
ab press ArrowLeft >/dev/null
expect "前一张是特别扁的：左右顶到边，往右划着看" \
  "$P.open() && $P.name().startsWith('全景长卷') && $S.\$('.photo-view').scrollWidth > $S.\$('.photo-view').clientWidth * 1.5 || $P.name()"
ab eval "(async () => { for (let i = 0; i < 6; i++) { \
  $S.\$('.photo-view').dispatchEvent(new WheelEvent('wheel', { deltaX: 40, bubbles: true, cancelable: true })); await $P.frame(); } })()" >/dev/null
check "在特别扁的图上横着划：是看这张图，不换张、也不退回上一页" "$P.name().startsWith('全景长卷')"
ab press ArrowLeft >/dev/null
expect "再往前一张" "$P.open() && !$P.name().startsWith('全景长卷')"
ab eval "(async () => { $P.was = $P.said(); for (let i = 0; i < 8; i++) { \
  $P.big().dispatchEvent(new WheelEvent('wheel', { deltaX: 40, bubbles: true, cancelable: true })); await $P.frame(); } })()" >/dev/null
expect "两指横划：一次只翻一张" "$P.open() && parseInt($P.said()) === parseInt($P.was) + 1 || JSON.stringify([$P.was, $P.said()])"
# —— 两边的圆钮、右键、标星、移到废纸篓
ab press ArrowLeft >/dev/null
expect "回到一般的一张" "$P.open() && $P.said() === $P.was"
ab mouse move 1390 420 >/dev/null
expect "鼠标到了右边那一截：右边那颗圆钮浮出来，左边的不出" \
  "(() => { const seen = (side) => getComputedStyle($S.\$('.photo-nav[data-side=\"' + side + '\"]')).opacity; \
    return seen(1) === '1' && seen(-1) === '0' || seen(1) + ' ' + seen(-1); })()"
ab eval "$S.\$('.photo-nav[data-side=\"1\"]').click()" >/dev/null
expect "点它：到下一张，图没有缩回去" "$P.open() && parseInt($P.said()) === parseInt($P.was) + 1 || $P.said()"
ab eval "$P.big().dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: 700, clientY: 300 }))" >/dev/null
expect "图上点右键：这一条的菜单，最前面是复制图内文字、导出图片；已经是大图了，没有「查看大图」" \
  "(() => { const rows = $S.\$\$('[role=\"menuitem\"]').map((one) => one.textContent); \
    return rows[0] === '复制图内文字' && rows[1]?.startsWith('导出图片') && !rows.some((one) => one.startsWith('查看大图')) \
      && rows.some((one) => one.startsWith('移到废纸篓')) || rows.join('、'); })()"
ab press Escape >/dev/null
expect "Esc 先收起菜单，图还开着" "!$S.\$('[role=\"menuitem\"]') && $P.open()"
ab eval "$P.was = $P.said(); $P.gone = $P.name(); $P.press('KeyT', 't')" >/dev/null
expect "T：选分类的小面板贴着最底下那颗按钮（防：贴着墙上看不见的那一格）" \
  "(() => { const pick = $S.\$('.pick'), add = $S.\$('.pane-foot [data-act=\"cat\"]'); if (!pick) return '没出来'; \
    const a = $P.box(pick), b = $P.box(add); return Math.abs(a.x - b.x) < 60 && a.bottom < b.y || JSON.stringify([a, b]); })()"
ab press Escape >/dev/null
expect "收起小面板，图还开着" "!$S.\$('.pick') && $P.open()"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'Backspace', key: 'Backspace', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "⌘⌫ 移到废纸篓：后一张顶上来，还是大图" "$P.open() && $P.said() === $P.was.replace('40', '39') && $P.name() !== $P.gone || JSON.stringify([$P.was, $P.said(), $P.name()])"
# —— 离开再回来
ab eval "$P.was = $P.name(); $S.\$('.sb-nav [data-source=\"x\"]').click()" >/dev/null
expect "去别的来源：大图不留在上面" "$S.detail() === 'split' && !$S.\$('.photo-big')"
ab eval "(async () => { window.dispatchEvent(new KeyboardEvent('keydown', { code: 'BracketLeft', key: '[', metaKey: true, bubbles: true })); \
  for (let i = 0; i < 60 && !$P.big(); i++) await $P.frame(); \
  $P.flew = $P.flights().some((one) => one.effect.getKeyframes().some((k) => 'width' in k)); })()" >/dev/null
expect "退回来：还是那一张开着，直接摆好、不再飞一回" "$P.flew === false && $P.open() && $P.name() === $P.was || JSON.stringify([$P.flew, $P.name(), $P.was])"
ab eval "$S.\$('.photo-stage').dispatchEvent(new MouseEvent('click', { bubbles: true, clientX: innerWidth - 10, clientY: 400 }))" >/dev/null
expect "点图外面的空处：缩回去" "$P.shut()"
# —— 最窄的窗口
ab set viewport 520 640 >/dev/null
expect "最窄的窗口：墙重新排好（检查自己的准备）" "$P.still() && $P.crooked().length === 0 && innerWidth === 520"
ab eval "$P.cards()[0].click()" >/dev/null
expect "最窄的窗口里：图左右离窗口边一样宽，「关闭」让开红绿灯，最底下放不下的日期整个不露、露着的不截断（防：挤成一团、写半截）" \
  "(() => { if (!$P.open()) return '没停稳'; const b = $P.box($P.big()), close = $P.box($S.\$('.detail-body [aria-label=\"关闭\"]')); \
    const facts = $P.box($S.\$('.photo-facts')), [name, size, day] = [...$S.\$('.photo-facts').children].map($P.box); \
    return b.x === innerWidth - b.right && close.x > 90 && day.y >= facts.bottom && size.right <= facts.right && name.w > 40 \
      || JSON.stringify([b, close, facts, name, size, day]); })()"
ab set viewport 1440 900 >/dev/null
no_page_errors "图片墙：放大看着换张"
fi
