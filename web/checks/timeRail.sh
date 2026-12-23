# 网页检查：X 列表右边的时间轴和滚动时浮出的日期（browserCheck.sh 拼进来跑，接在 listBrowse.sh 后面、用 browserCheck.sh 里的 open_shell；
# 第 1 段第 09 张工单第四段后半，DESIGN.md「十二」）。新原型「时间轴」那几条改写过来：分段、放不下并成年、「你在这里」、程序坞放大、
# 浮条写时间和条数、点和拖跳到一段的开头、聚焦后 ↑↓ 一段段跳、Esc 放开、滚轮照样滚列表、不到三段藏起来、左右让出一样宽、藏起系统滚动条。
# 每个 ✓ 后面写着它防什么问题。鼠标用真鼠标（ab mouse）；滚轮这个工具只会打在窗口左上角，改成直接发给时间轴。
ab set viewport 1440 900 >/dev/null
open_shell "?many=10000"
sc="$S.listScroller()"
line="parseFloat(getComputedStyle($sc).scrollPaddingTop)"
bar="$S.\$('.time-rail-bar')"
ticks="$S.\$\$('.time-rail-tick')"
here_k="$ticks.findIndex((t) => t.classList.contains('here'))"
# 第 k 根横线的圆心（屏幕上）
tick_xy() { ab eval "(() => { const r = $ticks.at($1).getBoundingClientRect(); return Math.round(r.right - 2) + ' ' + Math.round(r.top + r.height / 2); })()" | tr -d '"'; }
click_tick() { local xy=(${(s: :)$(tick_xy $1)}); ab mouse move ${xy[1]} ${xy[2]} >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null; }
# 眼前那条：露在工具栏下面那条线下的第一条（和列表报的一样往线下多认 4 像素：钉在线上的那条，上一条的下沿也压在线上）；
# 它是哪年哪月存的、上沿离那条线多远
eye_row="(() => { const y = $sc.getBoundingClientRect().top + $line + 4; return $S.rows().find((r) => r.getBoundingClientRect().bottom > y); })()"
eye_month="(() => { const d = new Date(window.__fakeShell.items.find((i) => String(i.id) === $eye_row.dataset.itemId).saved_at); return d.getFullYear() + '年' + (d.getMonth() + 1) + '月'; })()"
eye_off="Math.abs($eye_row.getBoundingClientRect().top - $sc.getBoundingClientRect().top - $line)"

expect "1 万条（2019 到 2026 年）：时间轴出来了" "!!$bar && $ticks.length >= 3"
# 时间轴数的是「全部」这一段；工具栏上「未读」后面的数字另问（filter=unread，待定第 39 张），不算在这里。
# 它开窗口时问一回，听到后台在了再问一回：CI 的虚拟机慢时两下分开到，所以只看问过、不数几回；
# 听到后台在了是等 0.12 秒再问（一下来好几件事只问一回），时间轴先画出来时它可能还没问，所以等着看
rail_counts="$S.countRequests().filter((p) => !p.includes('filter=unread'))"
counted_ok="${rail_counts}.length === 2 && ${rail_counts}[1].includes('edges=') && $S.countRequests().some((p) => p.includes('filter=unread'))"
expect "条数问后台数（先问最早最新，再按分界数），不把整张列表读出来" "$counted_ok"
# 没过时把问过的几回打出来（只留前面一截），下回一眼看出是多问了还是没问
[[ $(ab eval "$counted_ok") == true ]] || print -r -- "  问过的条数：$(ab eval "JSON.stringify($S.countRequests().map((p) => p.slice(0, 48)))")"
check "放得下：间距在最小和最大之间，整组在白块里（防：七年一百多个月挤成一团、或者伸出窗口）" "(() => { const y = $ticks.map((t) => t.getBoundingClientRect().top), d = y.slice(1).map((v, i) => v - y[i]), b = $bar.getBoundingClientRect(), s = $sc.getBoundingClientRect(); return Math.min(...d) >= $S.px('--rail-step-min') - .01 && Math.max(...d) <= 2 * $S.px('--rail-step') + .01 && b.top >= s.top + $line - 1 && b.bottom <= s.bottom; })()"
ab eval "window.__tall = $ticks.length" >/dev/null
ab set viewport 1440 600 >/dev/null
expect "窗口压矮到放不下：从最早的一年起整年并成一根，根数变少（防：间距小于 6 点不准）" "$ticks.length < window.__tall && (() => { const y = $ticks.map((t) => t.getBoundingClientRect().top); return y.slice(1).every((v, i) => v - y[i] >= $S.px('--rail-step-min') - .01); })()"
low=(${(s: :)$(tick_xy -1)})
ab mouse move ${low[1]} $((low[2] - 20)) >/dev/null
ab mouse move ${low[1]} ${low[2]} >/dev/null
expect "最后一根是最早的那一年（2019年），一年一根" "/^2019年[\\d,]+条$/.test($S.\$('.time-rail-tip').textContent)"
ab mouse move 700 300 >/dev/null
ab set viewport 1440 900 >/dev/null
expect "窗口拉回来：又一个月一根" "$ticks.length === window.__tall"
check "有轴时藏起系统滚动条（它就是这个列表的滚动条，不要两条）" "getComputedStyle($sc).scrollbarWidth === 'none'"
check "停在最上面：「你在这里」是第一根，深一点、长一点" "$here_k === 0 && ${ticks}[0].getBoundingClientRect().width === $S.px('--rail-tick-here') && ${ticks}[1].getBoundingClientRect().width === $S.px('--rail-tick')"
rail_seen="getComputedStyle($S.\$('.time-rail')).opacity"
expect "平时收着，看不见一排横线（界面整理第 02 张，防：列表右边老竖着一排短线，和图、时间挤在一起）" "$rail_seen === '0'"
# 只出来一会儿，机器慢时问的那一下可能已经收了：让页面自己记最深到过多少。
# 照人滚的样子一直滚着，到全露出来才停手：只滚一下的话，机器卡住的那会儿它还没淡入完就开始收，永远到不了 1（2026-12-23 #670 的 CI）
ab eval "window.__rail = 0; window.__railWatch = setInterval(() => { window.__rail = Math.max(window.__rail, Number($rail_seen)); \
  if (window.__rail < 1) $sc.scrollTop += 10; }, 30); $sc.scrollTop += 300; true" >/dev/null
expect "滚起来：跟着浮出的日期一起出来（防：收着以后找不到它）" "window.__rail === 1"
expect "停下一会儿：又收起来" "$rail_seen === '0'"
ab eval "clearInterval(window.__railWatch); true" >/dev/null
ab eval "$sc.scrollTop = 0" >/dev/null
expect "（回到最上面，收好了）" "$here_k === 0 && $rail_seen === '0'"

# —— 鼠标放上去：像程序坞一样放大，旁边的浮条写这一段的时间和条数
mid=$(ab eval "Math.floor($ticks.length / 2)")
xy=(${(s: :)$(tick_xy $mid)})
ab mouse move $((xy[1] - 10)) $((xy[2] - 30)) >/dev/null
ab mouse move ${xy[1]} ${xy[2]} >/dev/null
expect "正对着的那根放大到最长，离得越远越短（防：只亮一根、看不出放大镜）" "(() => { const w = $ticks.map((t) => t.getBoundingClientRect().width); return Math.abs(w[$mid] - $S.px('--rail-tick-max')) < .5 && w[$mid - 1] < w[$mid] && w[$mid - 2] < w[$mid - 1] && w[$mid - 3] < w[$mid - 2]; })()"
expect "鼠标到了右边那条：时间轴出来（防：收着时碰不到）" "$rail_seen === '1'"
check "浮条出来了，写这一段的时间和条数（防：只看到横线，不知道是哪段时间）" "$bar.classList.contains('tip-on') && /^\\d{4}年(\\d+月)?[\\d,万.]+条$/.test($S.\$('.time-rail-tip').textContent)"
ab mouse move 700 450 >/dev/null
expect "鼠标离开：浮条收起，横线缩回" "!$bar.classList.contains('tip-on') && ${ticks}[$mid].getBoundingClientRect().width === $S.px('--rail-tick')"

# —— 点一下：跳到那一段的开头，停在第一条的位置
ab eval "window.__tip = null; window.__asked = $S.requests().length" >/dev/null
click_tick $mid
expect "点中间那根：列表跳过去（问的是那一刻之前存的一小段，不是整段三千条）" "$S.requests().slice(window.__asked).some((p) => p.includes('until=') && p.includes('limit=50'))"
expect "那一段最新的一条停在第一条的位置（防：跳到半截、或者钻到工具栏下面）" "$eye_off < 1 && $here_k === $mid"
check "眼前那条是浮条上写的那个月存的" "$S.\$('.time-rail-tip').textContent.startsWith($eye_month)"
check "点过以后焦点在轴上（好接着按 ↑↓），鼠标点的不画焦点那一圈" "document.activeElement === $bar && getComputedStyle($bar).outlineStyle === 'none'"
still_first="$S.detail() === 'split' && $S.\$('.tweet-detail-author')?.textContent === '@' + window.__fakeShell.items[0].author_handle && !$S.\$('.item-row[data-selected]')"
check "详情还开着第 1 条，跳到的那些行没被选中（跳过去只是看看，不换开着的那条）" "$still_first"

# —— 聚焦后 ↑↓ 一段一段地跳
ab press ArrowDown >/dev/null
expect "按 ↓：到下一段（更早的）的开头" "$here_k === $mid + 1 && $eye_off < 1"
ab press ArrowUp >/dev/null
expect "停在一段开头时按 ↑：回到上一段（更新的）的开头" "$here_k === $mid && $eye_off < 1"
ab eval "$sc.scrollTop += 400" >/dev/null
sleep 0.3
ab eval "$bar.focus()" >/dev/null
ab press ArrowUp >/dev/null
expect "滚到一段中间再按 ↑：先回到这一段的开头（防：一下跳过了自己这一段的开头）" "$here_k === $mid && $eye_off < 1"
check "↑↓ 是时间轴的，不是列表换着看的（详情还是第 1 条）" "$still_first"
ab press Escape >/dev/null
expect "按 Esc：放开时间轴，详情不关（一层层退，第一层是轴）" "document.activeElement !== $bar && $S.detail() === 'split'"

# —— 按住拖：跟着手跳，松开停在最后那一段
first=(${(s: :)$(tick_xy 1)})
last=(${(s: :)$(tick_xy -2)})
ab mouse move ${first[1]} ${first[2]} >/dev/null
ab mouse down >/dev/null
ab mouse move ${first[1]} $(( (first[2] + last[2]) / 2 )) >/dev/null
sleep 0.2
ab mouse move ${last[1]} ${last[2]} >/dev/null
ab mouse up >/dev/null
expect "从第二根拖到倒数第二根：停在倒数第二段的开头（防：拖着走时前面几回装好了又把列表换回去）" "$here_k === $ticks.length - 2 && $eye_off < 1"

# —— 鼠标停在轴上时滚轮照样滚列表；滚动时浮出日期
# 浮条停下 1.1 秒就收：机器挤时检查问到的时候它可能已经收了（待定第 96 张）。所以滚之前就盯着，亮过一回就记下当时的字和离正中多远
ab eval "$(cat <<JS
window.__chip = null;
{ const c = $S.\$('.date-chip'), s = $S.\$('.list-pane .list-row').parentElement;
  const look = () => {
    if (window.__chip || !c.classList.contains('on') || !c.textContent) return;
    const r = c.getBoundingClientRect(), b = s.getBoundingClientRect();
    window.__chip = { text: c.textContent, off: (r.left + r.right) / 2 - (b.left + b.right) / 2 };
  };
  // 前一步拖轴时它可能还亮着（一直亮着不会再变），先看一眼
  look();
  new MutationObserver(look).observe(c, { attributes: true, childList: true, characterData: true, subtree: true }); }
true
JS
)" >/dev/null
ab eval "window.__top = $sc.scrollTop; $bar.dispatchEvent(new WheelEvent('wheel', { deltaY: 600, bubbles: true, cancelable: true }))" >/dev/null
expect "在轴上滚滚轮：列表滚了（防：鼠标一到轴上就滚不动）" "$sc.scrollTop === window.__top + 600"
expect "滚动时浮出眼前那条的日期（滚过一屏以后）" "!!window.__chip \
|| JSON.stringify({ top: $sc.scrollTop, cls: $S.\$('.date-chip').className, text: $S.\$('.date-chip').textContent })"
check "浮出的日期在内容区正中（防：偏到一边，压在时间轴上）" "Math.abs(window.__chip.off) < 1 || JSON.stringify(window.__chip)"
sleep 1.4
check "停下一会儿收起来" "!$S.\$('.date-chip').classList.contains('on')"
click_tick 0
expect "点第一根：回到整张列表最上面（最新的那条）" "$sc.scrollTop === 0 && $S.eye()?.pos === 1"
sleep 0.3
check "在最上面：日期不浮出（日期就在眼前）" "!$S.\$('.date-chip').classList.contains('on')"
ab mouse move 700 300 >/dev/null

# —— 窄窗口：左右让出一样宽，内容左右对称
ab eval "$S.press('Escape')" >/dev/null
expect "关上详情" "$S.detail() === 'none'"
ab set viewport 900 800 >/dev/null
sleep 0.4
check "窗口窄、一次只显示一栏时：列表左右各让出一条窄道，一样宽（防：只让右边，内容偏到一边）" "(() => { const s = $sc.getBoundingClientRect(), l = $S.\$('.item-list').getBoundingClientRect(); return Math.abs((l.left - s.left) - $S.px('--lane')) < 1 && Math.abs((s.right - l.right) - $S.px('--lane')) < 1; })()"
check "时间轴在右边那条窄道里，碰得到的范围往左多出 rail-reach" "Math.abs($bar.getBoundingClientRect().right - $sc.getBoundingClientRect().right) < 1 && Math.abs($bar.getBoundingClientRect().width - $S.px('--lane') - $S.px('--rail-reach')) < 1"
ab set viewport 1440 900 >/dev/null

# —— 减少动态效果：两个浮条只淡入淡出，不上下、左右滑（DESIGN.md「动效」；codex-2 审时间轴时发现日期从 -6 滑到 0）
ab set media light reduced-motion >/dev/null
expect "后台浏览器照系统开了「减少动态效果」来" "matchMedia('(prefers-reduced-motion: reduce)').matches"
# 过渡里没有位移才给出位置（有就是 null）
still="(el) => getComputedStyle(el).transitionProperty.includes('transform') ? null : new DOMMatrix(getComputedStyle(el).transform)"
check "收着时：日期浮条已经在显示时的位置（只差透明度），过渡里没有位移" "(() => { const m = ($still)($S.\$('.date-chip')); return !!m && m.f === 0; })()"
check "收着时：时间轴旁的浮条已经在显示时的位置，过渡里没有位移" "(() => { const m = ($still)($S.\$('.time-rail-tip')); return !!m && m.e === 0; })()"
# 浮条停下 1.1 秒就收，电脑忙时问到已经收了（2026-12-23 本机）：滚之前就盯着，每变一下，亮着的就记下它离原位多远
ab eval "{ const c = $S.\$('.date-chip'); window.__chipY = [];
  new MutationObserver(() => { if (c.classList.contains('on')) window.__chipY.push(new DOMMatrix(getComputedStyle(c).transform).f); })
    .observe(c, { attributes: true }); $sc.scrollTop += 1200; } true" >/dev/null
expect "滚动时日期照样浮出来，位置不变（只变透明度）" "window.__chipY.length > 0"
check "浮出来的那一路都在原位，没有上下滑" "window.__chipY.every((y) => y === 0) || JSON.stringify(window.__chipY)"
ab set media light >/dev/null
expect "检查完关掉「减少动态效果」，后面的检查照常有动效" "!matchMedia('(prefers-reduced-motion: reduce)').matches"

# —— 跳到一段、数据还在路上时换了页：回来还是原来看到的地方（codex-2 审时间轴时复现：落到第 3716 条附近）
click_tick 0
expect "先回到最上面" "$sc.scrollTop === 0 && $S.eye()?.pos === 1"
ab mouse move 700 300 >/dev/null
ab eval "window.__fakeShell.pause()" >/dev/null
click_tick $mid
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "点了时间轴、回话还没到就切到废纸篓" "$S.title() === '废纸篓'"
ab eval "window.__fakeShell.resume()" >/dev/null
sleep 0.3
ab eval "$S.scopeRow('').click()" >/dev/null
expect "回话到了以后再回到全部推文：还停在最上面第 1 条（防：去废纸篓那会儿装来的那一段换上了，原来的位置丢了）" "$S.title() === '全部推文' && $S.eye()?.pos === 1 && $sc.scrollTop === 0"
ab eval "window.__fakeShell.pause()" >/dev/null
click_tick $mid
# 去一趟设置再回来（设置不是列表，列表一直装着；废纸篓是另一张列表，后台压着时回来要等重装）
ab eval "$S.\$('[data-foot=settings]').click()" >/dev/null
expect "换个顺序：点了时间轴、回话还没到就去设置" "!!$S.\$('.sb [data-leave]')"
ab eval "$S.\$('.sb [data-leave]').click()" >/dev/null
expect "先回到全部推文" "$S.title() === '全部推文' && $S.eye()?.pos === 1"
ab eval "window.__fakeShell.resume()" >/dev/null
sleep 0.3
check "回话这时才到：也不跳走，还停在第 1 条（防：页名一样，旧的那一回照样跳过去）" "$S.eye()?.pos === 1 && $sc.scrollTop === 0"
ab mouse move 700 300 >/dev/null

# —— 第一次数条数时后台没开：后台又在了再数（防：一共几条没变，时间轴一直不出来）
open_shell "?many=10000&paused"
ab eval "window.__fakeShell.setOnline(false); window.__fakeShell.resume()" >/dev/null
expect "后台没开时列表拿到了，时间轴数条数没数成：先不出来" "$S.rows().length > 0 && $S.countRequests().length >= 1 && !$bar"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台又在了：重新数，时间轴出来了" "!!$bar && $ticks.length >= 3"

# —— 换筛选：新的那份到之前，列表、详情、时间轴都摆着原来的，到了一起换（待定第 152 张：点「全部」「未读」列表左右跳一下——
# 中间有一两帧列表空着，正看着的那条找不到、详情当成关了，那一栏要变宽又缩回来；时间轴也重来一回、闪一下）。回话先压着，看等着的那会儿
open_shell "?many=10000"
expect "开着详情：先点开第一条" "!!$bar && $S.rows().length > 0 && ($S.rows()[0].click(), true)"
expect "详情开着、两栏并排" "document.querySelector('.win')?.dataset.detail === 'split'"
pick_filter() { ab eval "$S.\$\$('.list-pane .segmented-option').find((b) => b.textContent.trim().startsWith('$1')).click(); true" >/dev/null; }
# 每一帧记下：第一行是哪条、详情怎么排、侧栏开没开、那一栏多宽、时间轴在不在；steady 是这一帧和换之前一样（第一行可以换）
ab eval "(() => { const w = () => document.querySelector('.win'), width = () => Math.round(document.querySelector('.list-pane').getBoundingClientRect().width);
  window.__was = () => [$S.rows()[0]?.dataset.itemId ?? null, w().dataset.detail, w().dataset.sidebar, width(), !!$bar];
  window.__before = window.__was(); window.__frames = []; window.__recording = true;
  window.__steady = (f) => f[0] !== null && f[1] === 'split' && f[2] === window.__before[2] && f[3] === window.__before[3] && f[4];
  const f = () => { window.__frames.push(window.__was()); if (window.__recording) requestAnimationFrame(f); };
  requestAnimationFrame(f); return true; })()" >/dev/null
# 压着、点、等 0.2 秒、看、放行都在页面里一口气做完：等过 1 秒（useSteadyList 的 HOLD_MS）就照实摆「还在装」了，那一段下面另看。
# 分成几句命令的话，电脑忙时光命令之间就过了一秒多，看到的已经是「还在装」（2026-12-23 #670 的 CI）
check "回话还压着：列表还是原来那些、详情开着、侧栏和那一栏没变、时间轴还在（防：空一下、详情关一下，列表左右跳）" \
  "(async () => { window.__fakeShell.pause(); $S.\$\$('.list-pane .segmented-option').find((b) => b.textContent.trim().startsWith('未读')).click();
    await new Promise((done) => setTimeout(done, 200));
    const same = JSON.stringify(window.__was()) === JSON.stringify(window.__before);
    window.__fakeShell.resume(); return same; })()"
expect "放行：换成未读的那份，详情照旧开着" \
  "$S.requests().some((p) => p.includes('filter=unread')) && $S.rows().length > 0 && document.querySelector('.win').dataset.detail === 'split'"
sleep 0.8
# 机器挤的时候一秒画不出几帧：量够了再停，不拿「量得太少」当成跳了（2026-12-22 CI 上第一回没过，不一样的帧其实一个都没有）
ab wait --fn "window.__frames.length > 10" >/dev/null 2>&1 || true
ab eval "window.__recording = false" >/dev/null
# 没过时写出量了几帧、换之前的样子和不一样的头几帧
check "从点下去到换完，没有哪一帧列表空着、详情关上、侧栏冒出来、那一栏变宽、时间轴没了（防：待定第 152 张）" \
  "(() => { const bad = window.__frames.filter((f) => !window.__steady(f));
    return window.__frames.length > 10 && !bad.length ? true : JSON.stringify([window.__frames.length, window.__before, bad.slice(0, 4)]); })()"
# 后台忙、迟迟不回：等过 1 秒照实摆「还在装」（列表空着），正看着的那条照旧开着（换了筛选也留着它，feedCore 的 hold）
ab eval "window.__fakeShell.pause()" >/dev/null
pick_filter 全部
sleep 1.5
check "再点「全部」、回话压了 1.5 秒：列表照实空着在装，详情照旧开着、侧栏和那一栏没变（防：后台忙时一直摆着旧的；详情跟着关）" \
  "(() => { const f = window.__was(); return f[0] === null && f[1] === 'split' && f[2] === window.__before[2] && f[3] === window.__before[3]; })()"
ab eval "window.__fakeShell.resume()" >/dev/null
expect "放行：回到全部" "$S.rows().length > 0 && !!$bar && document.querySelector('.win').dataset.detail === 'split'"

# —— 不到三段：藏起来，窄道照样留着
open_shell "?empty"
ab eval "window.__fakeShell.add({ authorHandle: 'first_one', lead: '收进来的第一条' })" >/dev/null
expect "收进第一条：列表里有了" "$S.rows().length === 1"
sleep 0.6
check "只有一段：时间轴藏起来（像没画完的两根短线），系统滚动条也不藏" "!$bar && getComputedStyle($sc).scrollbarWidth !== 'none'"
no_page_errors "时间轴"
