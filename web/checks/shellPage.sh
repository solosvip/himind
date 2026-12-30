# 网页检查：窗口里的界面（index.html）的外壳（browserCheck.sh 拼进来跑，第 1 段第 08 张工单）。
# 新原型里这几条检查改写过来：侧栏与来源、只列收过的来源、侧栏选着的那一行看得全、侧栏图标是蓝的、工具栏毛玻璃、
# 工具栏在白块里（正式版没有白块：工具栏在各栏的顶上）、收藏也铺在纸上（正式版是一张纸铺满整扇窗口，docs/adr/0008、0009）。
# 新原型的工具栏挤的时候、窄窗口左右对称、铺满阅读（详情宽度里 X 的那部分；铺满时按 J 往下翻）、两指横划返回、一次划动共用也改写过来了。
# 还有：⌘1–9、详情开关、窗口变窄时各栏让位（跨过分界时详情滑过去）、分隔线（鼠标和键盘）、侧栏收起和浮出来、前进后退和菜单栏、
# 红绿灯和拖窗口的地方报给外框、减少动态效果。每个 ✓ 后面写着它防什么问题。
# 新原型那几条里说到分类、作者、搜索、⌘K、别的来源的，跟着各自的工单改写（第 13、14、18、19 张，别的来源第 2 段起）。
ab set viewport 1440 900 >/dev/null
open_shell ""
expect "外壳画出来了，列表接上了假外框" "$S.rows().length > 0"
# 工具栏那一条的中线，几段都要
mid="$S.px('--win-inset') + $S.px('--block-inset') + $S.px('--tb-band') / 2"

if section 1 侧栏、纸和工具栏; then
expect "字照 Mac 默认的画法：哪儿都没把字画成细的（细的在 1 倍的外接屏上，设置页那些小字发虚）" "$S.\$\$('*').every((el) => getComputedStyle(el).webkitFontSmoothing !== 'antialiased')"

# —— 侧栏与来源
check "侧栏按来源名单的顺序列出收过东西的来源（这一段只有 X）" "JSON.stringify($S.sources()) === '[\"x\"]'"
check "知识库是侧栏最上面的一行，在来源上面（知识库第 08 张；防：亮出来以后又藏回去）" \
  "$S.\$('.sb-nav .nav-row')?.hasAttribute('data-kb') === true && $S.\$('.sb-nav [data-kb]').textContent === '知识库'"
check "一打开在 X 的「全部推文」：标题只有一行，侧栏里「全部推文」那一行选着，来源 X 那一格垫浅一档的灰" "$S.title() === '全部推文' && $S.scopeRow('').hasAttribute('aria-current') \
  && $S.\$('[data-source=x]').getAttribute('aria-current') === 'page' \
  && getComputedStyle($S.\$('[data-source=x]')).backgroundColor === $S.color('--c-select-quiet')"
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "点「废纸篓」：标题换成「废纸篓」，最上面一行写清楚它不会自动清空（新原型的编造数据里废纸篓有一条）" "$S.title() === '废纸篓' && $S.\$('.list-pane .trash-note')?.textContent.includes('不会自动清空') === true"
check "侧栏里「废纸篓」那一行选着，「全部推文」不再选着" "$S.scopeRow('废纸篓').hasAttribute('aria-current') && !$S.scopeRow('').hasAttribute('aria-current')"
ab eval "$S.\$('[data-source=x]').click()" >/dev/null
expect "点侧栏的「X」：回到它的全部推文" "$S.title() === '全部推文' && $S.rows().length > 0"
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "再到废纸篓" "$S.title() === '废纸篓'"
ab eval "$S.slotKey(5)" >/dev/null
sleep 0.2
check "⌘5：侧栏里没有第二个来源，不管用" "$S.title() === '废纸篓'"
ab eval "$S.slotKey(1)" >/dev/null
expect "⌘1：侧栏最上面的知识库（防：按的和看到的先后对不上）" "$S.\$('.sb-nav [data-kb]')?.hasAttribute('aria-current') === true"
ab eval "$S.slotKey(4)" >/dev/null
expect "⌘4：切到侧栏里第一个来源（X，上面是知识库、提示词、助手）的全部推文" "$S.title() === '全部推文' && $S.scopeRow('').hasAttribute('aria-current')"

# —— 侧栏图标是蓝的
check "侧栏导航（各来源）的图标是强调色，选中的那一行也是" "$S.\$\$('.sb-nav .sb-source-icon').length > 0 \
  && $S.\$\$('.sb-nav .sb-source-icon').every((el) => getComputedStyle(el).color === $S.color('--c-accent'))"
check "下面那一栏（全部、废纸篓）的图标不是强调色，免得满屏都是蓝" "$S.\$\$('.sb-scope .nav-row-lead').every((el) => getComputedStyle(el).color !== $S.color('--c-accent'))"
ab eval "window.__fakeShell.setActive(false)" >/dev/null
expect "窗口到后台：外框说了，窗口写上「在后台」，导航图标变灰（和访达一样）" "$S.win().hasAttribute('data-inactive') \
  && $S.\$\$('.sb-nav .sb-source-icon').every((el) => getComputedStyle(el).color === $S.color('--c-icon'))"
ab eval "window.__fakeShell.setActive(true)" >/dev/null
expect "窗口回到前台：图标又是强调色" "!$S.win().hasAttribute('data-inactive') && getComputedStyle($S.\$('.sb-nav .sb-source-icon')).color === $S.color('--c-accent')"

# —— 一张纸铺满整扇窗口（新原型「收藏也铺在纸上」）
check "整扇窗口铺一张纸，默认白纸拉满、不透，钉在窗口上" "getComputedStyle($S.win()).backgroundImage.includes('rgb(255, 255, 255)') && getComputedStyle($S.win()).backgroundAttachment === 'fixed'"
check "列表直接写在纸上：不垫白块、没有影子（docs/adr/0008）" "getComputedStyle($S.\$('.list-pane .scroller')).backgroundImage === 'none' && $S.alpha(getComputedStyle($S.\$('.list-pane .scroller')).backgroundColor) === 0 && getComputedStyle($S.\$('.list-pane .scroller')).boxShadow === 'none'"
check "侧栏自己不铺底，只靠一圈细边和淡影子从纸上浮起来（docs/adr/0009）" "$S.alpha(getComputedStyle($S.\$('.sb')).backgroundColor) === 0 && getComputedStyle($S.\$('.sb')).boxShadow === $S.shadow('--glass-edge') + ', ' + $S.shadow('--sh-panel')"

# —— 工具栏毛玻璃
edge="$S.\$('.list-pane .edge')"
check "列表没滚动时看不出工具栏那一条的玻璃" "getComputedStyle($edge).opacity === '0'"
ab eval "$S.\$('.list-pane .scroller').scrollTop = 200" >/dev/null
expect "列表滚下去以后，工具栏后面那层毛玻璃出来了" "getComputedStyle($edge).opacity === '1'"
check "推文列表的顶条从窗口顶上盖到工具栏那一条为止，下面一条细线收住、不淡出（界面整理第 02 张，防：图从按钮后面透出来，花）" "$S.box($edge).top === 0 \
  && $S.box($edge).height === $S.px('--win-inset') + $S.px('--block-inset') + $S.px('--tb-band') && getComputedStyle($edge).maskImage === 'none' \
  && getComputedStyle($edge).boxShadow !== 'none'"
check "底下垫的是同一张纸面，几乎不透（bar-mix-flush）：推文列表图多字多，透出来就花（界面整理第 02 张）" "$S.alpha(getComputedStyle($edge).backgroundColor) === 0 \
  && getComputedStyle($edge, '::before').backgroundImage === getComputedStyle($S.win()).backgroundImage \
  && Math.abs(Number(getComputedStyle($edge, '::before').opacity) - $S.px('--bar-mix-flush') / 100) < 0.01"
check "滚过去的字糊得轻：还看得出一团团的字（糊到 20 以上字就化没了）" "(() => { const m = getComputedStyle($edge).backdropFilter.match(/blur\\(([\\d.]+)px\\)/); return !!m && Number(m[1]) > 0 && Number(m[1]) <= 12; })()"
ab eval "$S.\$('.list-pane .scroller').scrollTop = 0" >/dev/null
expect "滚回顶上，玻璃又看不出来" "getComputedStyle($edge).opacity === '0'"

# —— 工具栏在各栏的顶上，中线和红绿灯、侧栏顶上那一行对齐；红绿灯和按钮区报给外框
check "圆角套着同心（待定第 46 张）：侧栏 = 窗口 − 离边，侧栏里的灰块 = 侧栏 − 离边，列表的灰块 = 白块 − 离边（防：改了一处，里外的圆角不配，看着尖）" "(() => { const r = (el, pseudo) => parseFloat(getComputedStyle(el, pseudo).borderTopLeftRadius); return r($S.\$('.sb')) === $S.px('--r-win') - $S.px('--win-inset') && r($S.\$('.sb .nav-row'), '::before') === r($S.\$('.sb')) - ($S.box($S.\$('.sb .nav-row')).left - $S.box($S.\$('.sb')).left) && $S.px('--r-row') === $S.px('--r-block') - $S.px('--row-inset'); })()"
check "网页告诉外框把红绿灯摆在哪：离左边 traffic-x，高在工具栏那一条的中线" "JSON.stringify($S.sentLast('traffic')) === JSON.stringify({ type: 'traffic', x: $S.px('--traffic-x'), y: $mid })"
check "列表工具栏那一条的中线、侧栏顶上「隐藏侧栏」的中线都和红绿灯一样高" "$S.box($S.\$('.list-pane .tb')).mid === $mid && $S.box($S.\$('.sb-top button')).mid === $mid"
check "列表工具栏的标题在列表那一栏里，贴着内容的左线" "$S.inside($S.box($S.\$('.list-pane .tb-h')), $S.box($S.\$('.list-pane'))) && $S.box($S.\$('.list-pane .tb-h')).left === $S.box($S.rows()[0]).left + $S.px('--row-x')"
expect "「隐藏侧栏」报给了外框：点它是点，不是拖窗口" "$S.reported($S.\$('.sb-top button'))"

no_page_errors "外壳：侧栏、纸和工具栏"
fi

if section 2 详情开关、窗口变窄让位; then
# —— 详情：点一行打开，Esc、关闭按钮关上
ab eval "$S.rows()[1].click()" >/dev/null
expect "点第二条：详情在右边打开，写着这一条的作者，列表这一栏 648 宽（1440 宽时侧栏、列表、详情三栏放得下）" "$S.detail() === 'split' && $S.win().dataset.sidebar === 'open' \
  && $S.box($S.\$('.list-pane')).width === $S.px('--list-split-w') \
  && $S.\$('.tweet-detail-author')?.textContent === $S.rows()[1].querySelector('.item-row-name').title"
check "打开的那一行垫着选中的灰块" "$S.rows()[1].hasAttribute('data-selected') && !$S.rows()[0].hasAttribute('data-selected')"
check "详情的字直接写在纸上：不垫白块、没有影子" "getComputedStyle($S.\$('.detail-pane .scroller')).backgroundImage === 'none' && $S.alpha(getComputedStyle($S.\$('.detail-pane .scroller')).backgroundColor) === 0 && getComputedStyle($S.\$('.detail-pane .scroller')).boxShadow === 'none'"
check "详情工具栏后面的毛玻璃和列表的是同一种：一样糊、垫的是同一张纸（列表那条几乎不透、细线收住，详情那条淡出，界面整理第 03 张再合成一样）" \
  "(() => { const look = (el) => [getComputedStyle(el).backdropFilter, getComputedStyle(el, '::before').backgroundImage, $S.box(el).top].join(' | '); \
  const [a, b] = [$S.\$('.list-pane .edge'), $S.\$('.detail-pane .edge')]; return !!a && !!b && look(a) === look(b); })()"
check "列表和详情之间一条细线" "$S.shown($S.\$('.divider')) && getComputedStyle($S.\$('.divider'), '::before').backgroundColor === $S.color('--c-hairline')"
check "详情工具栏的关闭按钮在详情那一栏里，和列表工具栏一样高" "$S.inside($S.box($S.\$('.detail-pane .tb .cap-button')), $S.box($S.\$('.detail-pane'))) && $S.box($S.\$('.detail-pane .tb')).mid === $mid"
expect "关闭按钮也报给了外框" "$S.reported($S.\$('.detail-pane .tb .cap-button'))"
ab eval "$S.press('Escape')" >/dev/null
expect "按 Esc：详情关上，列表铺满" "$S.detail() === 'none' && $S.box($S.\$('.list-pane')).width === $S.box($S.\$('.stage')).width - $S.px('--block-inset')"
ab eval "$S.rows()[1].click()" >/dev/null
expect "再点开" "$S.detail() === 'split'"
ab eval "$S.\$('.detail-pane .tb .cap-button').click()" >/dev/null
expect "点详情左上角的关闭：详情关上" "$S.detail() === 'none'"

# —— 窗口变窄：先缩详情，再收起侧栏，两栏放不下时详情盖上来铺满（DESIGN.md「布局」）
ab eval "$S.rows()[1].click()" >/dev/null
expect "1440 宽开着详情：三栏" "$S.detail() === 'split' && $S.win().dataset.sidebar === 'open'"
ab set viewport 1280 800 >/dev/null
expect "拖到 1280 宽：侧栏收起，列表还是 648，详情变宽补上" "$S.win().dataset.sidebar === 'closed' && $S.detail() === 'split' && $S.box($S.\$('.list-pane')).width === $S.px('--list-split-w')"
expect "侧栏收起后，「显示侧栏」挪到列表工具栏左边、给红绿灯让出位置，标题跟在后面" "(() => { const b = $S.box($S.\$('.tb-sbback .cap-button')); return $S.shown($S.\$('.tb-sbback .cap-button')) && b.left >= $S.px('--traffic-x') + $S.px('--traffic-w') && b.mid === $mid && $S.box($S.\$('.list-pane .tb-h')).left > b.right; })()"
expect "侧栏整块滑出窗口以后藏起来（键盘也挪不进去），「显示侧栏」报给了外框" "getComputedStyle($S.\$('.sb')).visibility === 'hidden' && $S.box($S.\$('.sb')).right <= 0 && $S.reported($S.\$('.tb-sbback .cap-button'))"
ab set viewport 1000 800 >/dev/null
expect "拖到 1000 宽：一次只显示一栏，详情盖上来铺满、带浮起来的影子，不把列表压窄" \
  "$S.detail() === 'overlay' && $S.box($S.\$('.detail-pane')).width === 1000 && getComputedStyle($S.\$('.detail-pane')).boxShadow === $S.shadow('--sh-float')"
expect "盖上来的详情照同一张纸画；列表的工具栏让开，关闭按钮给红绿灯让出位置" "getComputedStyle($S.\$('.detail-pane')).backgroundImage === getComputedStyle($S.win()).backgroundImage && getComputedStyle($S.\$('.list-pane .tb')).opacity === '0' && $S.box($S.\$('.detail-pane .tb .cap-button')).left >= $S.px('--traffic-x') + $S.px('--traffic-w')"
check "盖上来的详情从窗口最左边铺起，正文在窗口正中（防：左边留 16 像一道空隙、正文偏右 8，2026-12-05 改）" \
  "$S.box($S.\$('.detail-pane')).left === 0 && (() => { const b = $S.box($S.\$('.tweet-detail')); return Math.abs(b.left - (innerWidth - b.right)) <= 1; })()"
ab set viewport 520 800 >/dev/null
close="$S.box($S.\$('.detail-pane .tb .cap-button')).left"
expect "窄到 520 还盖着：关闭按钮落在「显示侧栏」原来的地方（防：详情往左铺了，关闭按钮跟着挪去压红绿灯）" \
  "$S.detail() === 'overlay' && $close === $S.box($S.\$('.tb-sbback .cap-button')).left"
ab set viewport 1000 800 >/dev/null
ab eval "$S.press('Escape')" >/dev/null
expect "关上盖着的详情：它往右滑出去，回到铺满的列表，列表工具栏回来" "$S.detail() === 'none' && getComputedStyle($S.\$('.list-pane .tb')).opacity === '1'"
ab set viewport 1440 900 >/dev/null
expect "拉回 1440 宽：侧栏自己回来（收起是窗口窄了，不是你收的）" "$S.win().dataset.sidebar === 'open' && getComputedStyle($S.\$('.sb')).visibility === 'visible'"

no_page_errors "外壳：详情开关、窗口变窄让位"
fi

if section 3 拖窗口跨过分界、窄窗口; then
# —— 拖窗口跨过两栏 ⇄ 一栏的分界（新原型 slideCover）：详情的左边缘一路滑过去盖住列表、或退回去露出列表，
#    滑的途中列表不在底下重新折行；拖到一半又拖回去，从当时的位置往回滑，不跳
stage_x="$S.box($S.\$('.stage')).left"
split_x="($stage_x + 2 * $S.px('--block-inset') + $S.px('--list-split-w'))"
# 盖着时详情从窗口最左边铺起（这一栏离窗口边 win-inset）：左边不留一道空隙（2026-12-05 改）
over_x="($stage_x - $S.px('--win-inset'))"
slide="$S.frames().filter((f) => f.cover === 'slide')"
# 「真是滑过去的」：记到的帧里有一帧停在半路（不是一下从起点到终点）、一路不往回跳、
# 滑着的样子（data-cover=slide）从第一帧到滑完后的第一帧至少有动画时长的四分之一。
# 不按帧数数：帧数跟着机器快慢走，CI 的虚拟机几个浏览器并排跑时，滑到一半会整整卡 0.25～0.4 秒一帧不画，只记到 3、4 帧，
# 本机同一段一帧接一帧、没有一个长任务（待定第 114 张，三回现场都是这样）；量时长也不看记到的最后一帧，卡的那一下吞掉结尾也不冤枉。
# 一下跳过去的照样不过
slid="((s, down) => { const all = $S.frames(), after = all.find((f) => f.t > s.at(-1)?.t && f.cover !== 'slide'); \
  return s.length >= 3 && s.some((f) => f.left !== s[0].left && f.left !== s.at(-1).left) && $S.steady(s.map((f) => f.left), down) \
    && (after ?? s.at(-1)).t - s[0].t >= $S.px('--t-layout') / 4; })"
ab set viewport 1280 800 >/dev/null
ab eval "$S.rows()[1].click()" >/dev/null
expect "1280 宽开着详情：两栏，侧栏收着" "$S.detail() === 'split' && $S.win().dataset.sidebar === 'closed' && !$S.win().dataset.cover"
ab eval "$S.record(1400, 'resize')" >/dev/null
ab set viewport 1000 800 >/dev/null
expect "拖到 1000 宽：详情盖上来，滑完不留盖着的样子" "$S.frames().done === true && $S.detail() === 'overlay' && !$S.win().dataset.cover"
# 没过时印出记到的滑动帧（几帧、每帧的左边缘和时刻、分界和盖住的位置），好看是帧不够、起点晚了还是真跳了（待定第 103 张）；
# 再印记到的每一帧（时刻、盖没盖、左边缘）：一帧滑着的都没记到时（待定第 185 张），看是整段滑动卡在两帧中间、还是根本没滑
check "跨过分界的那一下：详情的左边缘从列表右边一路往左滑过来（停过半路、不往回跳）" "(() => { const s = $slide, split = $split_x, over = $over_x; \
const ok = $slid(s, true) && s[0].left > (split + over) / 2 && s.at(-1).left >= over; \
return ok || JSON.stringify({ frames: s.length, split, over, left: s.map((f) => f.left), t: s.map((f) => f.t), \
all: $S.frames().map((f) => [f.t, f.cover, f.left]) }); })()"
check "滑的途中列表一直是 648 宽：不在详情底下重新折行" "$slide.every((f) => f.list === $S.px('--list-split-w'))"
# 这条和下面「拖到一半拖回去」没过时，印出记到的每一帧（时刻、盖没盖、列表多宽、详情左边缘），看是掉帧、晚了还是真跳了（待定第 105 张）
frames_seen="JSON.stringify({ frames: $S.frames().map((x) => [x.t, x.cover, x.list, x.left]) })"
check "滑完列表一下铺满（盖着看不见），不慢慢变宽" "(() => { const f = $S.frames(), end = f.findLastIndex((x) => x.cover === 'slide'), full = $S.box($S.\$('.list-pane')).width; \
const ok = full > $S.px('--list-split-w') && f.slice(end + 1).every((x) => x.list === $S.px('--list-split-w') || x.list === full) && f.at(-1).list === full \
&& f.at(-1).left === $over_x; return ok || JSON.stringify({ full, over: $over_x, end }) + ' ' + $frames_seen; })()"
check "一次只显示一栏时详情本来就铺满，没有「铺满窗口阅读」按钮" "!$S.\$('.detail-pane .cap-full')"
ab eval "$S.fullKey()" >/dev/null
sleep 0.2
check "一次只显示一栏时按 ⇧⌘↩ 不管用" "$S.detail() === 'overlay'"
ab eval "$S.record(1400, 'resize')" >/dev/null
ab set viewport 1280 800 >/dev/null
expect "拉回 1280 宽：又是两栏，滑完不留盖着的样子" "$S.frames().done === true && $S.detail() === 'split' && !$S.win().dataset.cover"
check "退回去的那一下：详情的左边缘从左边一路往右滑回列表右边" "(() => { const s = $slide, split = $split_x, over = $over_x; \
const ok = $slid(s, false) && s[0].left < (split + over) / 2 && $S.frames().at(-1).left === split; \
return ok || JSON.stringify({ frames: s.length, split, over, left: s.map((f) => f.left), t: s.map((f) => f.t), end: $S.frames().at(-1)?.left }); })()"
check "退回去时列表在底下先换好 648 宽，露出来时已经排好" "$slide.every((f) => f.list === $S.px('--list-split-w'))"
ab eval "$S.record(1600, 'resize')" >/dev/null
ab set viewport 1000 800 >/dev/null
ab set viewport 1280 800 >/dev/null
expect "拖窄又马上拖回去：最后还是两栏" "$S.frames().done === true && $S.detail() === 'split' && !$S.win().dataset.cover"
check "拖到一半拖回去：从当时的位置往回滑，中间不跳" "!$S.jumped() || $frames_seen"

# —— 工具栏挤的时候（新原型同名检查）：侧栏收着、开着详情、详情缩到最窄，按钮的字不折行、没有东西伸出工具栏，标题完整
crowded="(() => { const lines = (el) => { const r = document.createRange(), tops = new Set(); [...el.querySelectorAll('*'), el].flatMap((n) => [...n.childNodes]).filter((n) => n.nodeType === 3 && n.textContent.trim()).forEach((n) => { r.selectNodeContents(n); [...r.getClientRects()].forEach((x) => tops.add(Math.round(x.top))); }); return tops.size; }; return $S.\$\$('.pane .tb').flatMap((tb) => { const edge = $S.box(tb.closest('.pane')); return [...tb.querySelectorAll('button')].filter((b) => $S.shown(b) && (lines(b) > 1 || !$S.inside($S.box(b), edge))).map((b) => b.getAttribute('aria-label') || b.textContent); }); })()"
tight=$(ab eval "$S.px('--win-inset') + 2 * $S.px('--block-inset') + $S.px('--list-split-w') + $S.px('--detail-min-w')")
ab set viewport $tight 800 >/dev/null
expect "窗口窄到两栏刚好放得下：详情缩到最窄" "$S.detail() === 'split' && $S.box($S.\$('.detail-pane')).width === $S.px('--detail-min-w')"
check "最挤的时候：工具栏上的按钮不折行、不伸出自己那一栏" "JSON.stringify($crowded) === '[]'"
check "最挤的时候：标题「全部推文」完整显示" "$S.\$('.list-pane .tb-h').scrollWidth <= $S.\$('.list-pane .tb-h').clientWidth"
ab eval "$S.press('Escape')" >/dev/null
expect "关上详情" "$S.detail() === 'none'"

# —— 窄窗口左右对称（新原型同名检查；时间轴让出的窄道跟第 09 张工单来）：900 宽、详情关着，推文左右离这一栏的边一样远
ab set viewport 900 800 >/dev/null
expect "900 宽、详情关着：列表铺满这一栏" "$S.detail() === 'none' && $S.box($S.\$('.list-pane')).width === $S.box($S.\$('.stage')).width - $S.px('--block-inset')"
# 等它对上：列表铺满以后推文那一行还在跟着挪，只量一次会量早（待定第 102 张）
expect "900 宽：推文左右留白一样" "(() => { const c = $S.\$('.list-pane .scroller'), p = $S.box(c), r = $S.box($S.rows()[1]); \
return Math.abs((r.left - p.left) - (p.left + c.clientWidth - r.right)) <= 1; })()"
# 没开详情时列表也不窄过 list-min-w：侧栏开着放不下就自己收起，宽回来自己出来（待定第 77 张）
fits=$(ab eval "$S.px('--win-inset') + $S.px('--sidebar-w') + $S.px('--panel-gap') + $S.px('--block-inset') + $S.px('--list-min-w')")
ab set viewport $fits 800 >/dev/null
expect "$fits 宽、详情关着：侧栏开着，列表正好是最窄（list-min-w）" "$S.win().dataset.sidebar === 'open' && $S.box($S.\$('.list-pane')).width === $S.px('--list-min-w')"
ab set viewport $((fits - 1)) 800 >/dev/null
expect "再窄 1：侧栏自己收起，列表铺满（防：最窄的窗口里列表只剩 224，一行推文挤成一条）" "$S.win().dataset.sidebar === 'closed' && $S.box($S.\$('.list-pane')).width > $S.px('--list-min-w')"
ab set viewport 520 800 >/dev/null
full="$S.box($S.\$('.stage')).width - $S.px('--block-inset')"
expect "520 宽（最窄）：侧栏还收着，列表铺满" "$S.win().dataset.sidebar === 'closed' && $S.box($S.\$('.list-pane')).width === $full"
ab set viewport 1440 900 >/dev/null
expect "拉回 1440：侧栏自己回来" "$S.win().dataset.sidebar === 'open'"

no_page_errors "外壳：拖窗口跨过分界、窄窗口"
fi

if section 4 分隔线; then
# —— 分隔线（新原型 外壳.js）：按住拖改列表的宽度、详情吃掉剩下的；列表最窄 list-min-w，详情最窄 detail-min-w；双击回到 648
ab eval "$S.rows()[1].click()" >/dev/null
expect "1440 宽开着详情：三栏" "$S.detail() === 'split' && $S.win().dataset.sidebar === 'open' && $S.box($S.\$('.list-pane')).width === $S.px('--list-split-w')"
expect "分隔线穿过工具栏那一条，报给外框当按钮区（在那一截按住是拖分隔线，不是拖窗口）" "$S.reported($S.\$('.divider'))"
ab eval "window.__both = $S.box($S.\$('.list-pane')).width + $S.box($S.\$('.detail-pane')).width" >/dev/null
drag_to() { local xy; xy=$(ab eval "$S.center($S.\$('.divider'), $1)"); xy=${xy//\"/}; ab mouse move ${=xy} >/dev/null; }
drag_to 0
ab mouse down >/dev/null
check "按住分隔线：整扇窗口是左右箭头，不选中字" "$S.win().hasAttribute('data-dragging') && getComputedStyle($S.\$('.list-pane .scroller')).cursor === 'col-resize' && getComputedStyle($S.\$('.list-pane')).userSelect === 'none'"
drag_to -60
expect "往左拖 60：列表窄 60，详情宽 60，跟着手不带动画" "$S.box($S.\$('.list-pane')).width === $S.px('--list-split-w') - 60 && $S.box($S.\$('.list-pane')).width + $S.box($S.\$('.detail-pane')).width === window.__both"
drag_to -1000
expect "一直往左拖：列表停在最窄 list-min-w" "$S.box($S.\$('.list-pane')).width === $S.px('--list-min-w')"
drag_to 2000
expect "一直往右拖：详情剩最窄 detail-min-w 就停" "$S.box($S.\$('.detail-pane')).width === $S.px('--detail-min-w')"
ab mouse up >/dev/null
check "松开：不再是拖的样子，列表停在拖到的宽度" "!$S.win().hasAttribute('data-dragging') && $S.box($S.\$('.list-pane')).width === window.__both - $S.px('--detail-min-w')"
ab set viewport 1700 900 >/dev/null
expect "窗口拉宽 260：列表还是拖到的那么宽，多出来的都给详情" "$S.box($S.\$('.list-pane')).width === window.__both - $S.px('--detail-min-w') && $S.box($S.\$('.list-pane')).width + $S.box($S.\$('.detail-pane')).width === window.__both + 260"
ab set viewport 1420 900 >/dev/null
expect "窗口窄一点：拖宽的那截先让掉，侧栏还开着、详情还是最窄" "$S.win().dataset.sidebar === 'open' && $S.box($S.\$('.detail-pane')).width === $S.px('--detail-min-w') && $S.box($S.\$('.list-pane')).width > $S.px('--list-split-w')"
ab set viewport 1440 900 >/dev/null
# 先等两栏照新的宽度排好再双击：CI 的虚拟机慢，撞上过窗口刚变宽、界面下一帧才重排，双击落在分隔线原来的位置上没点中
expect "窗口回到原来的宽：两栏加起来回到原来那么宽" "!$S.animating() && $S.box($S.\$('.list-pane')).width + $S.box($S.\$('.detail-pane')).width === window.__both"
# 双击以前记下分隔线收到几回按下、双击（待定第 16 张：CI 上偶发等 25 秒列表没回到 648，本机复现不出）：
# 没过时印出列表多宽、收到几回、是不是还在拖，再碰到照印出来的查。
# 待定第 113 张印出来过两回「分隔线一回按下、双击都没收到」，那时 ab dblclick 说做成了（被盖住时它会说没做成、这一串就停在那一行）：
# 再记下整页收到的每一下按下、双击落在谁身上、在哪，和现在分隔线正中是谁——分清是压根没到页面、还是落到了别的东西上
ab eval "window.__dbl = { down: 0, dbl: 0, hits: [] }; \
  const who = (e) => e.target.tagName.toLowerCase() + [...e.target.classList].map((c) => '.' + c).join(''); \
  for (const type of ['pointerdown', 'dblclick']) \
    document.addEventListener(type, (e) => window.__dbl.hits.push([type, who(e), e.clientX, e.clientY]), true); \
  $S.\$('.divider').addEventListener('pointerdown', () => window.__dbl.down++); \
  $S.\$('.divider').addEventListener('dblclick', () => window.__dbl.dbl++)" >/dev/null
ab dblclick .divider >/dev/null
expect "双击分隔线：列表回到 648" "$S.box($S.\$('.list-pane')).width === $S.px('--list-split-w') || (() => { \
  const d = $S.\$('.divider').getBoundingClientRect(), top = document.elementFromPoint(d.left + d.width / 2, d.top + d.height / 2); \
  return JSON.stringify({ list: $S.box($S.\$('.list-pane')).width, ...window.__dbl, dragging: $S.win().hasAttribute('data-dragging'), \
    animating: $S.animating(), at: d.left, middle: top && top.tagName.toLowerCase() + [...top.classList].map((c) => '.' + c).join('') }); })()"
ab eval "$S.\$('.divider').focus()" >/dev/null
check "分隔线键盘停得上去，读屏念得出它是什么、现在多宽" "document.activeElement === $S.\$('.divider') && $S.\$('.divider').getAttribute('role') === 'separator' && $S.\$('.divider').getAttribute('aria-label') === '列表的宽度' && Number($S.\$('.divider').getAttribute('aria-valuenow')) === $S.px('--list-split-w')"
ab press ArrowRight >/dev/null
expect "按 →：列表宽一档（sp-16）" "$S.box($S.\$('.list-pane')).width === $S.px('--list-split-w') + $S.px('--sp-16')"
ab press End >/dev/null
expect "按 End：列表拉到最宽，详情剩最窄" "$S.box($S.\$('.detail-pane')).width === $S.px('--detail-min-w')"
ab press Home >/dev/null
expect "按 Home：列表到最窄 list-min-w" "$S.box($S.\$('.list-pane')).width === $S.px('--list-min-w')"
# 侧栏收着时列表工具栏左边还要放红绿灯和「显示侧栏」：列表最窄再宽出那一截，拖窄了的也让到这；侧栏开回来照拖的（待定第 101 张）
list_fits="(() => { const tb = $S.\$('.list-pane .tb'), list = $S.box($S.\$('.list-pane')).width; \
return tb.scrollWidth <= tb.clientWidth && list > $S.px('--list-min-w') && list === Number($S.\$('.divider').getAttribute('aria-valuemin')); })()"
ab eval "$S.toggleKey()" >/dev/null
expect "拖到最窄以后收起侧栏：列表宽出那一截，工具栏放得下（防：搜索按钮顶出列表、压在分隔线上）" "$S.win().dataset.sidebar === 'closed' && $list_fits"
ab eval "$S.toggleKey()" >/dev/null
expect "侧栏开回来：列表回到拖的最窄 list-min-w" "$S.win().dataset.sidebar === 'open' && $S.box($S.\$('.list-pane')).width === $S.px('--list-min-w')"
ab eval "$S.toggleKey()" >/dev/null
expect "再收起侧栏" "$S.win().dataset.sidebar === 'closed' && $list_fits"
ab eval "$S.\$('.divider').focus()" >/dev/null
ab press ArrowRight >/dev/null
expect "侧栏收着时按 →：宽一档" "$S.box($S.\$('.list-pane')).width > Number($S.\$('.divider').getAttribute('aria-valuemin'))"
ab press Home >/dev/null
expect "侧栏收着时按 Home：最窄也是宽出一截的那么宽" "$list_fits"
ab eval "$S.toggleKey()" >/dev/null
expect "侧栏开回来" "$S.win().dataset.sidebar === 'open'"
ab eval "$S.\$('.divider').focus()" >/dev/null
ab press Enter >/dev/null
expect "按 ↩：列表回到 648（和双击一样）" "$S.box($S.\$('.list-pane')).width === $S.px('--list-split-w')"

no_page_errors "外壳：分隔线"
fi

if section 5 铺满窗口阅读; then
ab eval "$S.rows()[1].click()" >/dev/null
expect "分栏开着第二条、停稳了（检查自己的准备）" "$S.detail() === 'split' && $S.rows()[1].hasAttribute('data-selected') && !$S.animating()"
# —— 铺满窗口阅读（新原型「铺满阅读」「详情宽度」）：⇧⌘↩ 铺满，Esc 先退回分栏（和系统里退出全屏一样），再按一次才关
# 铺满前开着的是第几条（铺满时列表藏着、不一定画着它）
ab eval "window.__from = Number($S.\$('.item-row[data-selected]').getAttribute('aria-posinset'))" >/dev/null
ab eval "$S.fullKey()" >/dev/null
expect "按 ⇧⌘↩：铺满窗口，侧栏和列表让开，详情从窗口最左边铺到最右边" "$S.detail() === 'full' && $S.win().dataset.sidebar === 'closed' \
&& getComputedStyle($S.\$('.list-pane')).visibility === 'hidden' && $S.box($S.\$('.detail-pane')).left === 0 && $S.box($S.\$('.detail-pane')).width === 1440"
check "铺满时正文还是读的一组那么宽（detail-read-w），在窗口正中（防：偏右 8）" \
  "(() => { const b = $S.box($S.\$('.tweet-detail')); return b.width === $S.px('--detail-read-w') && Math.abs(b.left - (innerWidth - b.right)) <= 1; })()"
check "左上角是关闭和「恢复分栏」：恢复分栏的悬停说明写 Esc，关闭不再写 Esc（Esc 先退回分栏）" "$S.\$('.detail-pane .cap-full').getAttribute('aria-label') === '恢复分栏' && $S.\$('.detail-pane .cap-full').dataset.tipKey === 'Esc' && !$S.\$('.detail-pane .tb .cap-button').dataset.tipKey"
expect "铺满时列表那边藏着的「显示侧栏」点不到，也不报给外框" "getComputedStyle($S.\$('.tb-sbback .cap-button')).visibility === 'hidden' && !$S.reported($S.\$('.tb-sbback .cap-button')) && $S.reported($S.\$('.detail-pane .cap-full'))"
ab eval "$S.toggleKey()" >/dev/null
expect "铺满时按 ⌥⌘S：侧栏浮出来，不退出铺满" "$S.win().dataset.peek === 'in' && $S.detail() === 'full'"
ab eval "$S.press('Escape')" >/dev/null
expect "按 Esc：先收回浮着的侧栏，还铺满着" "!$S.win().dataset.peek && $S.detail() === 'full'"
# 铺满时按 J 一路往下翻（新原型「铺满阅读」）：列表藏着，看详情里是哪一条；退回分栏后列表滚到翻到的那一条
paged="'@' + window.__fakeShell.items.filter((i) => !i.trashed)[window.__from - 1 + 8]?.author_handle"
ab eval "window.__paged = false; $S.hits('KeyJ', 'j', 8, 80).then(() => (window.__paged = true))" >/dev/null
expect "铺满时按 8 下 J：一路往下翻到往下第 8 条，还铺满着" "window.__paged === true && $S.detail() === 'full' && $S.\$('.tweet-detail-author')?.textContent === $paged"
ab eval "$S.press('Escape')" >/dev/null
expect "再按 Esc：退回分栏，详情还开着、还是翻到的那条，侧栏回来" "$S.detail() === 'split' && $S.win().dataset.sidebar === 'open' && $S.\$('.tweet-detail-author')?.textContent === $paged"
expect "退出来以后列表滚到翻到的那一条，整条看得见（防：列表还停在铺满之前的地方，不知道翻到哪了）" "(() => { const r = $S.\$('.item-row[data-selected]'), sc = $S.listScroller(); if (!r || $S.animating()) return false; const a = sc.getBoundingClientRect(), b = r.getBoundingClientRect(); return Number(r.getAttribute('aria-posinset')) === window.__from + 8 && b.top >= a.top + parseFloat(getComputedStyle(sc).scrollPaddingTop) - 1 && b.bottom <= a.bottom + 1; })()"
check "分栏时按钮写「铺满窗口阅读 ⇧⌘↩」" "$S.\$('.detail-pane .cap-full').getAttribute('aria-label') === '铺满窗口阅读' && $S.\$('.detail-pane .cap-full').dataset.tipKey === '⇧⌘↩'"
ab eval "$S.\$('.detail-pane .cap-full').click()" >/dev/null
expect "点「铺满窗口阅读」：也铺满" "$S.detail() === 'full'"
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "铺满时换一页（到废纸篓）" "$S.title() === '废纸篓'"
ab eval "$S.scopeRow('').click()" >/dev/null
expect "再回来：不再铺满，详情摆回分栏" "$S.title() === '全部推文' && $S.detail() === 'split'"
ab eval "$S.fullKey()" >/dev/null
expect "再铺满" "$S.detail() === 'full'"
ab eval "$S.\$('.detail-pane .tb .cap-button').click()" >/dev/null
expect "铺满时点关闭：详情关上，侧栏、列表回来" "$S.detail() === 'none' && $S.win().dataset.sidebar === 'open' && getComputedStyle($S.\$('.list-pane')).visibility === 'visible'"
ab eval "$S.rows()[1].click()" >/dev/null
expect "再点开一条：是分栏，不是铺满" "$S.detail() === 'split'"
ab eval "$S.press('Escape')" >/dev/null
expect "关上" "$S.detail() === 'none'"

no_page_errors "外壳：铺满窗口阅读"
fi

if section 6 侧栏收起、浮出来; then
ab eval "$S.press('Escape')" >/dev/null
expect "关上详情（检查自己的准备）" "$S.detail() === 'none' && $S.win().dataset.sidebar === 'open'"
# —— 侧栏收起（⌥⌘S）、浮出来（docs/adr/0009：盖在列表上时用网页自己的毛玻璃）
ab eval "$S.toggleKey()" >/dev/null
expect "按 ⌥⌘S：侧栏收起" "$S.win().dataset.sidebar === 'closed' && getComputedStyle($S.\$('.sb')).visibility === 'hidden'"
ab set viewport 1700 900 >/dev/null
sleep 0.3
check "你收起的：窗口再宽也不自己展开" "$S.win().dataset.sidebar === 'closed'"
ab set viewport 1440 900 >/dev/null
ab eval "$S.\$('.tb-sbback .cap-button').click()" >/dev/null
expect "点「显示侧栏」：侧栏回来，放得下就排回原位、不浮着" "$S.win().dataset.sidebar === 'open' && !$S.win().dataset.peek"
ab set viewport 1280 800 >/dev/null
ab eval "$S.rows()[1].click()" >/dev/null
expect "1280 宽开着详情：侧栏放不下，收着" "$S.detail() === 'split' && $S.win().dataset.sidebar === 'closed'"
ab eval "$S.\$('.tb-sbback .cap-button').click()" >/dev/null
expect "点「显示侧栏」却放不下：侧栏浮出来盖在列表上，详情不被挤掉" "$S.win().dataset.peek === 'in' && $S.detail() === 'split' && $S.box($S.\$('.sb')).left === $S.px('--win-inset')"
check "浮着的侧栏用毛玻璃糊住底下的字，带浮起来的影子" "getComputedStyle($S.\$('.sb')).backdropFilter !== 'none' && getComputedStyle($S.\$('.sb')).boxShadow === $S.shadow('--glass-edge') + ', ' + $S.shadow('--sh-float') && $S.alpha(getComputedStyle($S.\$('.sb')).backgroundColor) > 0"
ab eval "$S.press('Escape')" >/dev/null
expect "按 Esc：先收回浮着的侧栏（详情还开着），滑完不留痕迹" "!$S.win().dataset.peek && $S.detail() === 'split'"
ab mouse move 600 400 >/dev/null
ab mouse move 2 400 >/dev/null
expect "鼠标停在窗口最左边：侧栏浮出来" "$S.win().dataset.peek === 'in'"
ab mouse move 200 400 >/dev/null
sleep 0.6
check "鼠标在侧栏上：不收" "$S.win().dataset.peek === 'in'"
ab mouse move 900 400 >/dev/null
expect "鼠标往右离开侧栏：一会儿收回" "!$S.win().dataset.peek"
# 真鼠标回到最左边一路都在动（离开最左边那一下感应带才又灵），这里先停一下中间再过去
ab mouse move 600 400 >/dev/null
ab mouse move 2 400 >/dev/null
expect "又回到最左边：再浮出来" "$S.win().dataset.peek === 'in'"
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "在浮着的侧栏里选了一项：到了那一页，侧栏收回" "$S.title() === '废纸篓' && !$S.win().dataset.peek"
ab mouse move 900 400 >/dev/null
ab eval "$S.scopeRow('').click()" >/dev/null
expect "回到全部推文：离开时开着的那条又摆回详情里（同一页里换着看不算一步，回来摆回原样）" "$S.title() === '全部推文' && $S.detail() === 'split' && $S.rows()[1].hasAttribute('data-selected')"
ab eval "$S.\$('.tb-sbback .cap-button').click()" >/dev/null
expect "再让侧栏浮出来" "$S.win().dataset.peek === 'in'"
ab set viewport 1440 900 >/dev/null
expect "拉宽到 1440：浮着的侧栏直接归位" "$S.win().dataset.sidebar === 'open' && !$S.win().dataset.peek"

# —— 侧栏选着的那一行看得全：窗口很矮、下面那一栏要滚才看得到时，直接进废纸篓，那一行也完整露出来
ab set viewport 1440 230 >/dev/null
ab eval "$S.scopeRow('').click()" >/dev/null
sleep 0.3
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "窗口矮到下面那一栏装不下：进废纸篓时「废纸篓」那一行完整露出来" "$S.inside($S.box($S.scopeRow('废纸篓')), $S.box($S.\$('.sb-scope')))"
ab set viewport 1440 900 >/dev/null
ab eval "$S.scopeRow('').click()" >/dev/null

check "窗口里的界面根上挂着公用零件的那一层（提示条、菜单、悬停说明、确认框画在它里面）" "!!document.querySelector('body > .toasts')"
no_page_errors "外壳：侧栏收起、浮出来"
fi

# —— 前进后退（新原型「两指横划返回」「一次划动共用」）：⌘[ ⌘]、两指横划、菜单栏「显示」里的返回前进走同一条路。
#    换一个页面记一步（从侧栏切过去也算，但不出「‹」），同一个列表里换着看哪一条不算；划够了才算，竖着滚为主的不算。
#    「‹」只在从内容里点进去的页面出（作者、分类），跟着第 13、14 张工单检查；一次划动怎么切有小测试（shared 的 oneSwipe）
if section 7 前进后退; then
menu="$S.sentLast('menu')"
expect "一打开：没有可退的，菜单栏的「返回」「前进」是灰的，写「隐藏侧栏」，快捷键是现在这一套；自动开着第一条，「铺满窗口阅读」能点" "(({ keys, ...rest }) => keys.back === 'cmd+BracketLeft' && JSON.stringify(rest) === JSON.stringify({ type: 'menu', sidebar: true, full: false, canFull: true, back: false, forward: false }))($menu)"
ab eval "$S.swipe(-20, 10)" >/dev/null
expect "一开始没有可退的：往右划不动，箭头也不冒出来" "$S.swiped() && $S.title() === '全部推文' && window.__swipe.mid.on === false"
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "从侧栏切到废纸篓：记一步，菜单栏的「返回」能点了；从侧栏切过来的不出「‹」" "$S.title() === '废纸篓' && $menu.back === true && !$S.\$('.list-pane .tb [aria-label^=\"返回\"]')"
ab eval "$S.swipe(-20, 10)" >/dev/null
expect "往右划够了：退回全部推文" "$S.swiped() && $S.title() === '全部推文'"
check "划着的时候窗口左边冒出返回的箭头" "window.__swipe.mid.dir === 'back' && window.__swipe.mid.on === true && $S.box($S.\$('.swipe-nav')).left < $S.px('--sp-16')"
check "划完箭头缩回去，没有残留" "!$S.\$('.swipe-nav').hasAttribute('data-on')"
expect "退回来以后：菜单栏的「前进」能点了" "$menu.forward === true && $menu.back === false"
ab eval "$S.swipe(20, 10)" >/dev/null
expect "往左划：前进回废纸篓" "$S.swiped() && $S.title() === '废纸篓'"
ab eval "$S.swipe(-10, 6)" >/dev/null
expect "只划了一点点：不算" "$S.swiped() && $S.title() === '废纸篓'"
ab eval "$S.swipe(-20, 10, { dy: 40 })" >/dev/null
expect "斜着往下滚（竖着为主，横着的也够远）：不算横划" "$S.swiped() && $S.title() === '废纸篓'"
ab eval "$S.scopeRow('').click()" >/dev/null
expect "再从侧栏回全部推文：往回有两步" "$S.title() === '全部推文'"
ab eval "$S.swipe(-20, 10, { tail: { after: 250, dx: -200 } })" >/dev/null
expect "一划只退一页：惯性的尾巴不再退第二页，手停后冷却的 300ms 里再划一大下也不算" "$S.swiped() && $S.title() === '废纸篓'"
ab eval "$S.navKey('back')" >/dev/null
expect "⌘[：退回全部推文" "$S.title() === '全部推文'"
ab eval "$S.navKey('forward')" >/dev/null
expect "⌘]：前进回废纸篓" "$S.title() === '废纸篓'"
ab eval "window.__fakeShell.command('back')" >/dev/null
expect "菜单栏点「返回」：退回全部推文" "$S.title() === '全部推文'"
ab eval "window.__fakeShell.command('forward')" >/dev/null
expect "菜单栏点「前进」：前进回废纸篓" "$S.title() === '废纸篓'"
ab eval "$S.scopeRow('').click()" >/dev/null
expect "回全部推文" "$S.title() === '全部推文'"
ab eval "$S.rows()[1].click()" >/dev/null
ab eval "$S.rows()[2].click()" >/dev/null
expect "换着看第 2、3 条" "$S.rows()[2].hasAttribute('data-selected')"
ab eval "$S.navKey('back')" >/dev/null
expect "同一个列表里换着看不算一步：⌘[ 一下就回到废纸篓" "$S.title() === '废纸篓'"
ab eval "$S.navKey('forward')" >/dev/null
expect "⌘] 回来：还开着刚才看的第 3 条" "$S.title() === '全部推文' && $S.detail() === 'split' && $S.rows()[2].hasAttribute('data-selected')"
expect "开着详情：菜单栏的「铺满窗口阅读」能点了" "$menu.canFull === true && $menu.full === false"
ab eval "window.__fakeShell.command('toggleFull')" >/dev/null
expect "菜单栏点「铺满窗口阅读」：铺满，菜单栏改写「恢复分栏」" "$S.detail() === 'full' && $menu.full === true"
ab eval "window.__fakeShell.command('toggleFull')" >/dev/null
expect "再点：恢复分栏" "$S.detail() === 'split' && $menu.full === false"
ab eval "window.__fakeShell.command('toggleSidebar')" >/dev/null
expect "菜单栏点「隐藏侧栏」：侧栏收起，菜单栏改写「显示侧栏」" "$S.win().dataset.sidebar === 'closed' && $menu.sidebar === false"
ab eval "window.__fakeShell.command('toggleSidebar')" >/dev/null
expect "再点：侧栏回来" "$S.win().dataset.sidebar === 'open' && $menu.sidebar === true"
no_page_errors "前进后退"

fi

if section 8 工具栏底下、减少动态效果、一条都没收过; then
# —— 滚到工具栏那一条底下的内容是隔着毛玻璃看见的，那一截照样是拖窗口的地方（和 Mac 自带的应用一样），不报给外框
# 列表在最顶上，新存的才出现在最上面
ab eval "$S.\$('.list-pane .scroller').scrollTop = 0" >/dev/null
ab eval "window.__fakeShell.add({ authorHandle: 'long_one', lead: '很长的一条。'.repeat(200) + ' https://example.com/long' })" >/dev/null
expect "收进一条很长的推文" "$S.rows()[0]?.querySelector('.item-row-name').title === '@long_one'"
ab eval "$S.rows()[0].click()" >/dev/null
expect "打开它" "$S.\$('.tweet-detail-author')?.textContent === '@long_one'"
ab set viewport 1440 110 >/dev/null
# 往下滚到正文最后那个链接停在工具栏那一条底下（离窗口顶 20）
ab eval "(() => { const sc = $S.\$('.detail-pane .scroller'); sc.scrollTop += $S.\$('.detail-pane .tweet-detail-text a').getBoundingClientRect().top - 20; })()" >/dev/null
# 滚动本身不重报按钮区，这里把窗口拉高 1 让它重报一次；等到拉高以后的那次已经报上去（分隔线从顶到底，高度和窗口一样）再看
ab set viewport 1440 111 >/dev/null
link="$S.\$('.detail-pane .tweet-detail-text a')"
expect "详情往下滚，正文里的链接停在工具栏那一条底下：它不报给外框（关闭按钮照样报）" "$S.sentLast('controls').rects.some((r) => r.h === innerHeight) && $S.box($link).top < $S.px('--win-inset') + $S.px('--block-inset') + $S.px('--tb-band') && $S.box($link).bottom > 0 && $S.reported($S.\$('.detail-pane .tb .cap-button')) && !$S.reported($link)" || { print -r -- "  当时：$(ab eval "JSON.stringify({ tall: innerHeight, divider: $S.sentLast('controls').rects.some((r) => r.h === innerHeight), band: $S.px('--win-inset') + $S.px('--block-inset') + $S.px('--tb-band'), link: $S.box($link), close: $S.box($S.\$('.detail-pane .tb .cap-button')), closeReported: $S.reported($S.\$('.detail-pane .tb .cap-button')), linkReported: $S.reported($link), running: document.getAnimations().filter((a) => a.playState === 'running').map((a) => [a.animationName ?? a.transitionProperty ?? 'js', a.effect?.target?.className ?? '', Math.round(a.currentTime ?? -1), a.effect?.getComputedTiming().endTime]), rects: $S.sentLast('controls').rects, reports: window.__fakeShell.sent.filter((m) => m.type === 'controls').length })" 2>&1)"; false; }
ab set viewport 1440 900 >/dev/null

# —— 减少动态效果（DESIGN.md「动效」：位移一律改成淡入淡出）：详情进出、跨过分界、侧栏收起和浮出都只淡入淡出
open_shell ""
ab set media light reduced-motion >/dev/null
expect "后台浏览器照系统开了「减少动态效果」来" "matchMedia('(prefers-reduced-motion: reduce)').matches"
ab set viewport 1280 800 >/dev/null
ab eval "$S.watchAnimations()" >/dev/null
ab eval "$S.rows()[1].click()" >/dev/null
expect "打开一条：详情只淡入，不从右边推进来" "$S.detail() === 'split' && $S.animations().length > 0 && !$S.animations().some((a) => $S.moves(a.frames))"
ab set viewport 1000 800 >/dev/null
expect "拖窄到一次只显示一栏：详情不滑过来，原地淡入盖上" "$S.detail() === 'overlay' && !$S.win().dataset.cover && $S.animations().some((a) => a.el.includes('detail-pane') && a.frames[0].opacity === 0) && !$S.animations().some((a) => $S.moves(a.frames))"
ab eval "$S.press('Escape')" >/dev/null
expect "关上盖着的详情：淡出，不往右滑出去" "$S.detail() === 'none' && $S.animations().at(-1).el.includes('detail-pane') && $S.animations().at(-1).frames.at(-1).opacity === 0 && !$S.animations().some((a) => $S.moves(a.frames))"
ab set viewport 1440 900 >/dev/null
expect "拉回 1440 宽：侧栏回来" "$S.win().dataset.sidebar === 'open'"
ab eval "$S.toggleKey()" >/dev/null
expect "按 ⌥⌘S 收起侧栏：先淡出，再一下让出位置（不往左滑）" "(() => { const s = getComputedStyle($S.\$('.sb')), p = s.transitionProperty.split(', '), d = s.transitionDuration.split(', '); return $S.win().dataset.sidebar === 'closed' && s.opacity === '0' && parseFloat(d[p.indexOf('opacity')]) > 0 && d[p.indexOf('margin-left')] === '0s'; })()"
ab eval "$S.watchPeek()" >/dev/null
ab mouse move 600 400 >/dev/null
ab mouse move 2 400 >/dev/null
expect "鼠标停在窗口最左边：侧栏淡入浮出来，不从左边滑进来" "$S.win().dataset.peek === 'in' && getComputedStyle($S.\$('.sb')).animationName === 'peek-fade-in'"
ab mouse move 900 400 >/dev/null
expect "鼠标离开：侧栏淡出收回，不往左滑出去" "!$S.win().dataset.peek && $S.peeks().some(([p, a]) => p === 'out' && a === 'peek-fade-out') && $S.peeks().every(([p, a]) => p === '' || a.startsWith('peek-fade-'))"
check "两指横划没划够时，边上的箭头直接淡掉，不往回滑" "!getComputedStyle($S.\$('.swipe-nav')).transitionProperty.includes('transform')"
ab set media light >/dev/null
expect "检查完关掉「减少动态效果」，后面的检查照常有动效" "!matchMedia('(prefers-reduced-motion: reduce)').matches"
no_page_errors "减少动态效果"

# —— 只列收过的来源：一条都还没收过时，侧栏里没有 X；收进第一条，那一行出现
open_shell "?empty"
expect "一条都没收过：侧栏里一个来源都没有，列表那里说怎么收进来" "$S.sources().length === 0 && $S.\$('.list-pane .empty-state')?.textContent.includes('himind 按钮') === true"
check "没收过东西时工具栏不写「全部推文」" "$S.title() === ''"
ab eval "$S.slotKey(4)" >/dev/null
sleep 0.2
check "一条都没收过：⌘4 不管用（侧栏里还没有来源）" "$S.sources().length === 0 && $S.title() === ''"
ab eval "window.__fakeShell.add({ authorHandle: 'first_one', lead: '收进来的第一条' })" >/dev/null
expect "收进第一条推文：侧栏里 X 那一行出现，列表里有了这一条" "JSON.stringify($S.sources()) === '[\"x\"]' && $S.title() === '全部推文' && $S.rows().length === 1"
no_page_errors "一条都没收过的窗口"
fi
