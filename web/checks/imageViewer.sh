# 网页检查：看大图（browserCheck.sh 拼进来跑，接在 export.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 20 张工单）。
# 照新原型 推特.js 的 viewer 和 新原型/检查/看大图.js 改写：点详情里的图放大来看，比例不变，红绿灯那一角不被盖住；
# 几张图左右翻（按钮、← →、两指轻扫一次一张），到头停住不绕回；Esc、空格、点深色关掉；导出图片选 WebP、PNG，
# 提示条带「在访达中显示」；开着时别的键不往下交；图打不开时说一句、能重试。存了什么看假外框的 saves（fakeSaves.ts）。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__qv = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  // 一张纯色的图，宽高照给的（假外框的图是 data: 地址，看大图里照样画）
  const pic = (w, h, color) => 'data:image/svg+xml;utf8,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="' + w + '" height="' + h + '"><rect width="100%" height="100%" fill="' + color + '"/></svg>');
  const image = (w, h, color) => ({ kind: 'image', width: w, height: h, thumb: pic(w, h, color) });
  const rowOf = (id) => S.$('.item-row[data-item-id="' + id + '"]');
  const openRow = (id) => rowOf(id)?.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }));
  const detail = () => S.$('.detail-pane .detail-body:not(.detail-ghost) .tweet-detail[data-phase=ready]');
  const zooms = () => [...(detail()?.querySelectorAll('.tw-media-zoom') ?? [])];
  const qv = () => S.$('.qv:not([data-leaving])');
  const img = () => S.$('.qv:not([data-leaving]) .qv-img');
  const count = () => S.$('.qv .qv-count')?.textContent ?? '';
  const nav = (side) => S.$('.qv .qv-nav[data-side="' + side + '"]');
  const key = (k, mods = {}) => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: k, code: k === ' ' ? 'Space' : k, bubbles: true, cancelable: true, ...mods }));
  // 两指横划：一串横着的滚轮（dx 正是往左划，看下一张）
  const swipe = (dx, n = 8) => { for (let k = 0; k < n; k += 1) setTimeout(() => qv()?.dispatchEvent(new WheelEvent('wheel', { deltaX: dx, deltaY: 0, bubbles: true, cancelable: true })), k * 16); return true; };
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  const last = () => toasts().at(-1) ?? '';
  // 找最新那条上的按钮：提示条最多叠三条，前面留下的那条（同样带「在访达中显示」「撤销」）可能还没走，机器慢时更常见
  const toastAction = (label) => S.$$('.toast:not([data-leaving]) button').findLast((one) => one.textContent === label);
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item').map((one) => [one.querySelector('.menu-name')?.textContent, one.querySelector('.menu-key')?.textContent ?? '']);
  const heading = () => S.$('.menu:not([data-leaving]) .menu-head')?.textContent ?? '';
  const pick = (label) => S.$$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const ratio = (el) => { const r = el.getBoundingClientRect(); return r.width / r.height; };
  return { pic, image, rowOf, openRow, detail, zooms, qv, img, count, nav, key, swipe, toasts, last, toastAction, menu, heading, pick, ratio };
})();
JS
)" >/dev/null
P=window.__qv
ab eval "window.__qvMany = window.__fakeShell.add({ authorHandle: 'amu_tools', lead: '三张图：横的、竖的、方的', wire: { media: [$P.image(1600, 900, '#5b7fa6'), $P.image(600, 1200, '#a65b7f'), $P.image(800, 800, '#7fa65b')], published_at: '2026-10-22T08:00:00.000Z' } }); window.__qvOne = window.__fakeShell.add({ authorHandle: 'solo_pic', lead: '只有一张小图', wire: { media: [$P.image(320, 200, '#888888')] } }); true" >/dev/null
expect "新存的两条在列表最上面" "!!$P.rowOf(window.__qvMany) && !!$P.rowOf(window.__qvOne)"
ab eval "$P.openRow(window.__qvMany); true" >/dev/null
expect "打开三张图的那条：详情里三张图都能点开看大图，鼠标是放大镜（防：不知道图能点）" "$P.zooms().length === 3 && getComputedStyle($P.zooms()[0]).cursor === 'zoom-in' && $P.zooms()[0].getAttribute('aria-label') === '查看大图'"

# —— 打开：从第二张开始，放大出来，比例不变，背后深色
ab eval "window.__from = $P.zooms()[1].parentElement; $P.zooms()[1].click(); true" >/dev/null
expect "点第二张：看大图开了，从第二张开始，右上写「2 / 3」" "!!$P.qv() && $P.count() === '2 / 3'"
expect "放大出来的就是点的那张，竖图还是竖的（防：竖图被裁成横的、放大的是别的图）" "(() => { const one = $P.img(); return !!one && one.complete && one.naturalWidth === 600 && Math.abs($P.ratio(one) - 0.5) < 0.02; })()"
# 等放大的动画走完再量：CI 虚拟机头几帧画得慢，动画晚开始两三百毫秒，过 0.7 秒去量还差几像素（待定第 69 张）
expect "图在窗口正中，不超过窗口的 86% 宽、82% 高" "(() => { const r = $P.img().getBoundingClientRect(); return r.height <= innerHeight * 0.82 + 1 && r.width <= innerWidth * 0.86 + 1 && Math.abs(r.left + r.width / 2 - innerWidth / 2) < 2 && Math.abs(r.top + r.height / 2 - innerHeight / 2) < 2; })()"
check "铺满窗口的深色底，把后面糊掉（防：后面的列表照样看得清，分不清在看大图）" "(() => { const dim = getComputedStyle($S.\$('.qv-dim')); const box = $S.\$('.qv').getBoundingClientRect(); return dim.backgroundColor.startsWith('rgba(12, 12, 14') && dim.backdropFilter.includes('blur') && box.width === innerWidth && box.height === innerHeight; })()"
check "左上红绿灯那一角空着：看大图的按钮都在右边（照新原型：看大图时红绿灯照样在，点得到）" "(() => { const band = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--tb-band')) + 16; return $S.\$\$('.qv button').every((one) => { const r = one.getBoundingClientRect(); return r.width === 0 || r.left > 200 || r.top > band; }); })()"
check "后面的界面点不到、Tab 走不过去，焦点在看大图里（防：Tab 到看不见的列表按钮上）" "document.getElementById('root').inert === true && $S.\$('.qv').contains(document.activeElement)"
expect "报给外框的顶上那一条的按钮只剩看大图右上那几颗（下载、导出、关闭；防：点导出、关闭变成拖窗口；点被盖住的工具栏按钮的地方关掉看大图，别处却是拖窗口）" \
  "(() => { const rects = window.__fakeShell.sent.filter((one) => one.type === 'controls').at(-1)?.rects ?? [];
    const mine = $S.\$\$('.qv-bar button').map((one) => one.getBoundingClientRect());
    return rects.length === mine.length && mine.length === 3
      && rects.every((r) => mine.some((b) => Math.abs(r.x - b.left) < 2 && Math.abs(r.y - b.top) < 2)); })()"

# —— 左右翻：按钮、← →、两指轻扫；到头停住
ab eval "$P.nav('r').click(); true" >/dev/null
expect "点右边的圆按钮：到第三张「3 / 3」" "$P.count() === '3 / 3' && $P.img()?.naturalWidth === 800"
expect "到最后一张：右边的按钮淡掉藏起来（不绕回），左边的还在" "$P.nav('r').disabled && getComputedStyle($P.nav('r')).opacity === '0' && !$P.nav('l').disabled"
ab eval "$P.key('ArrowRight'); true" >/dev/null
ab wait 300 >/dev/null
check "最后一张再按 →：停在第三张，不绕回第一张（照工单：到头停住）" "$P.count() === '3 / 3' && $P.img().naturalWidth === 800"
ab eval "$P.key('ArrowLeft'); true" >/dev/null
expect "按 ←：回到第二张" "$P.count() === '2 / 3' && $P.img()?.naturalWidth === 600"
ab eval "$P.key('ArrowLeft'); true" >/dev/null
expect "再按 ←：第一张，左边的按钮藏起来" "$P.count() === '1 / 3' && $P.nav('l').disabled"
ab eval "$P.swipe(-30); true" >/dev/null
ab wait 400 >/dev/null
check "第一张往右划（看上一张）：停在第一张，也不返回上一页（防：划过头把整个页面退回去）" "$P.count() === '1 / 3' && !!$P.qv() && !!$P.rowOf(window.__qvMany)?.hasAttribute('data-selected')"
ab wait 300 >/dev/null
ab eval "$P.swipe(30); true" >/dev/null
expect "两指往左轻扫一次：到第二张" "$P.count() === '2 / 3'"
ab wait 400 >/dev/null
check "一次轻扫只翻一张（防：惯性把三张一下子翻完）" "$P.count() === '2 / 3'"

# —— 开着时别的键不往下交
ab eval "window.__starredBefore = window.__fakeShell.items.find((one) => one.id === window.__qvMany).starred; $P.key('s'); $P.key('j'); true" >/dev/null
ab wait 300 >/dev/null
check "按 S、J：不在看不见的列表上标星、换条（防：看着图按键，后面的那条被改了）" "window.__fakeShell.items.find((one) => one.id === window.__qvMany).starred === window.__starredBefore && $P.rowOf(window.__qvMany).hasAttribute('data-selected') && !!$P.qv()"

# —— 导出图片（下载与导出第 03 张把「存储」统一叫「导出」）
check "右上「导出图片」按钮，悬停说明写着它" "$S.\$('.qv [data-act=export]')?.dataset.tip === '导出图片'"
ab eval "$S.\$('.qv [data-act=export]').click(); true" >/dev/null
expect "点它：菜单标题「导出图片」，两项 WebP（体积小）、PNG（兼容性好）（照新原型）" \
  "$P.heading() === '导出图片' && JSON.stringify($P.menu()) === JSON.stringify([['WebP', '体积小'], ['PNG', '兼容性好']])"
check "菜单盖在看大图上面（防：菜单被深色底挡住）" "(() => { const r = $S.\$('.menu:not([data-leaving])').getBoundingClientRect(); const top = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2); return !!top?.closest('.menu'); })()"
ab eval "$P.key('Escape'); true" >/dev/null
expect "菜单开着时按 Esc：只关菜单，看大图还开着" "$P.menu().length === 0 && !!$P.qv()"
ab eval "$S.\$('.qv [data-act=export]').click(); true" >/dev/null
expect "又打开菜单" "$P.menu().length === 2"
ab eval "$S.holdToasts(); $P.pick('PNG'); true" >/dev/null
expect "选 PNG：叫外框存第二张，名字是「@账号 发布日期 第几张」.png，存进「下载」" "JSON.stringify(window.__fakeShell.saves.saved) === JSON.stringify(['/Users/me/Downloads/@amu_tools 2026-10-22 2.png'])"
check "发给外框的是这一张的原图地址、png" "(() => { const save = window.__fakeShell.sent.filter((one) => one.type === 'save').at(-1); return save.format === 'png' && save.src === $P.img().getAttribute('src') && save.name === '@amu_tools 2026-10-22 2'; })()"
expect "提示条：已导出到「下载」和导成的名字，带「在访达中显示」（防：存完不知道存哪了）" "$P.last() === '已导出到「下载」：@amu_tools 2026-10-22 2.png' && !!$P.toastAction('在访达中显示')"
check "提示条盖在看大图上面，点得到" "(() => { const r = $P.toastAction('在访达中显示').getBoundingClientRect(); return document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)?.closest('button') === $P.toastAction('在访达中显示'); })()"
ab eval "$P.toastAction('在访达中显示').click(); $S.letToastsGo()" >/dev/null
expect "点「在访达中显示」：叫外框在访达里选中存的那个文件" "JSON.stringify(window.__fakeShell.saves.revealed) === JSON.stringify(['/Users/me/Downloads/@amu_tools 2026-10-22 2.png'])"
ab eval "$S.\$('.qv [data-act=export]').click(); setTimeout(() => window.__qv.pick('WebP'), 100); true" >/dev/null
expect "再存成 WebP：名字一样、扩展名 .webp" "window.__fakeShell.saves.saved.at(-1) === '/Users/me/Downloads/@amu_tools 2026-10-22 2.webp' && window.__fakeShell.sent.filter((one) => one.type === 'save').at(-1).format === 'webp'"
ab eval "window.__fakeShell.saves.failure = '磁盘空间不足'; window.__shell.\$('.qv [data-act=export]').click();
  setTimeout(() => window.__qv.pick('PNG'), 100); true" >/dev/null
expect "导不成：提示条说为什么（防：点了没反应，以为导出了）" "$P.last() === '导出失败：磁盘空间不足'"
ab eval "window.__fakeShell.saves.failure = null; true" >/dev/null

# —— 关掉：Esc、空格、点深色；缩回原来那张，焦点回去
ab eval "$P.key('Escape'); true" >/dev/null
expect "按 Esc 关掉，图缩回去以后才拿掉；后面的界面又能点" "!$S.\$('.qv') && document.getElementById('root').inert === false"
check "详情还开着那一条（防：Esc 一下把详情也关了）" "!!$P.detail() && $P.rowOf(window.__qvMany).hasAttribute('data-selected')"
ab eval "$P.zooms()[0].focus(); $P.zooms()[0].click(); true" >/dev/null
expect "Tab 到第一张上按回车：从第一张开始" "$P.count() === '1 / 3'"
ab wait 600 >/dev/null
ab eval "$P.key(' '); true" >/dev/null
expect "按空格关掉（和「快速查看」一样）" "!$S.\$('.qv')"
check "关掉以后焦点回到打开前它在的那张图上（防：焦点丢到页面最开头，键盘用的人找不到刚才在哪）" "document.activeElement === $P.zooms()[0]"
ab eval "$P.zooms()[2].click(); true" >/dev/null
expect "点第三张" "$P.count() === '3 / 3'"
ab wait 600 >/dev/null
ab eval "$S.\$('.qv-dim').dispatchEvent(new MouseEvent('click', { bubbles: true })); true" >/dev/null
expect "点图外面的深色：关掉" "!$S.\$('.qv')"
ab eval "$P.zooms()[0].click(); true" >/dev/null
expect "又打开" "!!$P.qv()"
ab wait 600 >/dev/null
ab eval "$P.img().dispatchEvent(new MouseEvent('click', { bubbles: true })); true" >/dev/null
ab wait 300 >/dev/null
check "点图本身不关（防：想看清一点，一点就没了）" "!!$P.qv()"
ab eval "window.__fakeShell.command('back'); true" >/dev/null
expect "菜单栏里点了「返回」：先关掉看大图" "!$S.\$('.qv')"
ab wait 500 >/dev/null

# —— 只有一张：不写张数，没有左右按钮
ab eval "$P.openRow(window.__qvOne); true" >/dev/null
expect "打开只有一张小图的那条" "$P.zooms().length === 1"
ab eval "$P.zooms()[0].click(); true" >/dev/null
expect "只有一张：不写「1 / 1」，没有左右的圆按钮" "!!$P.qv() && !$S.\$('.qv .qv-count') && $S.\$\$('.qv .qv-nav').length === 0"
expect "比窗口小的图照原大小，不放大（防：320 宽的小图被拉成一大张糊的）" "Math.round($P.img().getBoundingClientRect().width) === 320"
ab eval "$P.key('ArrowRight'); $P.swipe(30); true" >/dev/null
ab wait 400 >/dev/null
check "一张图按 →、两指横划：还在这一张，看大图开着" "!!$P.qv() && $P.img().naturalWidth === 320"
ab eval "$P.key('Escape'); true" >/dev/null
expect "Esc 关掉" "!$S.\$('.qv')"

# —— 图打不开：说一句，能重试
ab eval "window.__qvBroken = window.__fakeShell.add({ authorHandle: 'broken_pic', lead: '图打不开', wire: { media: [{ kind: 'image', width: 800, height: 600, thumb: 'himind://files/item/999/1.webp' }] } }); true" >/dev/null
expect "又存了一条图打不开的" "!!$P.rowOf(window.__qvBroken)"
ab eval "$P.openRow(window.__qvBroken); true" >/dev/null
expect "打开它" "$P.zooms().length === 1"
ab eval "$P.zooms()[0].click(); true" >/dev/null
expect "看大图里那张没打开：写「这张图没打开」，有「重试」，导出的按钮灰掉（防：一大块黑，不知道怎么了）" \
  "(() => { const fail = $S.\$('.qv .qv-fail'); return !!fail && fail.textContent.includes('无法打开此图片') && \
  [...fail.querySelectorAll('button')].some((one) => one.textContent === '重试') && $S.\$('.qv [data-act=export]').disabled; })()"
ab eval "$S.\$('.qv .qv-fail button').click(); true" >/dev/null
expect "点重试：再试一次（还是打不开，又说一遍）" "!!$S.\$('.qv .qv-fail')"
ab eval "$P.key('Escape'); true" >/dev/null
expect "Esc 关掉" "!$S.\$('.qv')"
# —— 动图（X 的动图是循环播的短视频）：点了放大来看，照样循环播、没声音；导出的按钮点了直接导成 MP4（待定第 42 张）
# 能放的那段是 checks/pages/clip.webm（shellHelpers.js 的 sampleClip）
ab eval "$(cat <<'JS'
window.__qvClipReady = window.__shell.sampleClip().then((src) => {
  const F = window.__fakeShell, clip = { kind: 'clip', width: 320, height: 180, src, state: 'done' };
  const id = F.add({ authorHandle: 'gif_maker', lead: '一张动图', wire: { media: [{ kind: 'clip', width: 320, height: 180, thumb: window.__qv.pic(320, 180, '#5b7fa6') }], published_at: '2026-10-22T08:00:00.000Z' } });
  const it = F.items.find((one) => one.id === id);
  F.setDetail(id, { id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@gif_maker/内容.md',
    root: { id: 'g', url: it.url, author_handle: 'gif_maker', author_name: it.author_name, text: '一张动图', published_at: it.published_at, media: [clip], quote: [] }, thread: [], comments: [] });
  window.__qvClip = id;
  return true;
});
true
JS
)" >/dev/null
expect "拿到了一段动图、存进来一条（检查自己的准备）" "typeof window.__qvClip === 'number' && !!$P.rowOf(window.__qvClip)"
ab eval "$P.openRow(window.__qvClip); true" >/dev/null
expect "详情里的动图能点开看大图（防：动图点了没反应）" "$P.zooms().length === 1 && !!$P.detail().querySelector('.tw-clip')"
ab eval "$P.zooms()[0].click(); true" >/dev/null
# 没过时印出看大图里当时是什么（开没开、在不在退场、是视频还是图、它的属性和地址），再碰到照印出来的查（待定第 104 张）
expect "看大图里是那段动图在循环播、没声音，不是一张静的图" "(() => { const v = $S.\$('.qv:not([data-leaving]) video.qv-img'), el = $P.img(); \
const ok = !!v && v.loop && v.muted && v.autoplay && v.getAttribute('aria-label') === '动图'; \
return ok || JSON.stringify({ open: $S.\$\$('.qv').length, leaving: $S.\$\$('.qv[data-leaving]').length, fail: !!$S.\$('.qv .qv-fail'), tag: el?.tagName, \
label: el?.getAttribute('aria-label'), loop: el?.loop, muted: el?.muted, autoplay: el?.autoplay, ready: el?.readyState, \
src: (el?.currentSrc || el?.getAttribute('src') || '').slice(0, 40), zooms: $P.zooms().length }); })()"
check "导出的按钮写「导出动图」，点了不出格式菜单（防：给动图出 WebP、PNG，导出来一张静的图）" \
  "(() => { const b = $S.\$('.qv [data-act=export]'); return b.getAttribute('aria-label') === '导出动图' && !b.hasAttribute('aria-haspopup') && \
  !b.disabled; })()"
ab eval "window.__qvSaved = window.__fakeShell.saves.saved.length; $S.\$('.qv [data-act=export]').click(); true" >/dev/null
expect "点了直接叫外框导成 MP4，名字是「@账号 发布日期」.mp4" \
  "window.__fakeShell.saves.saved.length === window.__qvSaved + 1 && \
  window.__fakeShell.saves.saved.at(-1) === '/Users/me/Downloads/@gif_maker 2026-10-22.mp4' && \
  window.__fakeShell.sent.filter((one) => one.type === 'save').at(-1).format === 'mp4' && $P.menu().length === 0"
expect "提示条写导成了什么，带「在访达中显示」" "$P.last() === '已导出到「下载」：@gif_maker 2026-10-22.mp4' && !!$P.toastAction('在访达中显示')"
ab eval "$P.key('Escape'); true" >/dev/null
expect "Esc 关掉" "!$S.\$('.qv')"
no_page_errors "看大图"
