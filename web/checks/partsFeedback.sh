# 网页检查的设计规范页，接着 partsFloat.sh 在同一页上跑（browserCheck.sh 拼进来，第 1 段第 07 张工单）：
# 提示条、确认框、弹出窗口（第 34 张工单加的，还有勾选框、进度条），用真鼠标、真键盘走一遍；末尾开着「减少动态效果」把菜单、提示条、确认框和会滑的零件再看一遍（第 40 张工单）。每个 ✓ 后面写着它防什么问题。
# 用 partsFloat.sh 里的 mouse_at、click（提示条、确认框是浮在页面上的，挪鼠标不滚页面）。

# 提示条、确认框走了以后淡出画完、从页面上拿掉
toasts_gone() { ab wait --fn "document.querySelectorAll('.toast').length === 0" >/dev/null 2>&1 || true; }
dialogs_gone() { ab wait --fn "!document.querySelector('.confirm-backdrop')" >/dev/null 2>&1 || true; }
view_w="document.documentElement.clientWidth"
view_h="document.documentElement.clientHeight"

check "设计规范页有「提示条、确认框、弹出窗口」这一节" "!!document.getElementById('ds-feedback')"

# —— 提示条
toasts_gone
mouse_to "$P.part('toast-undo')"; click; sleep 0.4
check "点「移到废纸篓」：右下角出一条提示条，离窗口右边、下边各 sp-24，写着做成了什么，带「撤销」" "$P.toasts().length === 1 && Math.abs($P.box($P.toasts()[0]).right - ($view_w - $P.px('--sp-24'))) < 0.5 && Math.abs($P.box($P.toasts()[0]).bottom - ($view_h - $P.px('--sp-24'))) < 0.5 && $P.toasts()[0].textContent.startsWith('已将「黄昏街拍的提示词」移到废纸篓') && !!$P.toastAction(0, '撤销')"
check "提示条不抢焦点（还在刚点的按钮上），读屏软件会念出来；不占页面自己状态提示用的 role=status" "document.activeElement === $P.part('toast-undo') && $P.\$('.toasts').getAttribute('aria-live') === 'polite' && !$P.\$('.toasts').hasAttribute('role')"
check "提示条是浅玻璃：后面糊掉，带浮层的影子；图标不是勾时是灰的" "getComputedStyle($P.toasts()[0]).backdropFilter !== 'none' && getComputedStyle($P.toasts()[0]).boxShadow === $P.shadow('--sh-float') && getComputedStyle($P.toasts()[0].querySelector('.icon')).color === $P.token('--c-icon')"
mouse_at "$P.toastAction(0, '撤销')"; click
expect "点「撤销」：撤销了，这一条马上走" "$P.part('toast-result').textContent === '点了：撤销' && $P.toasts().length === 0"
toasts_gone
check "走了的提示条淡出后从页面上拿掉" "document.querySelectorAll('.toast').length === 0"

mouse_to "$P.part('toast-undo')"; click; sleep 0.3
ab eval "$P.toastAction(0, '撤销').focus()" >/dev/null; sleep 4.5
check "用键盘挪到提示条的「撤销」上：过了 4 秒也不走（来得及按）" "$P.toasts().length === 1 && document.activeElement === $P.toastAction(0, '撤销')"
ab press Enter >/dev/null
expect "在「撤销」上按 ↩：撤销了，这一条走" "$P.part('toast-result').textContent === '点了：撤销' && $P.toasts().length === 0"
toasts_gone

mouse_to "$P.part('toast-two')"; click; sleep 0.3
mouse_at "$P.toastAction(0, '查看')"; click
expect "两个按钮的提示条：点「查看」也算数，这一条走" "$P.part('toast-result').textContent === '点了：查看' && $P.toasts().length === 0"
toasts_gone

# 出来的那一刻、三条一起开始走的那一刻都在页面里记（待定第 156 张：原来点完再另发一句记时间，机器挤时晚记一秒上下，
# 到「过了 3 秒」时提示条其实已经过了 4 秒在淡出，或者开始走时算出来还不到 3.8 秒）。没过时印出两个时刻
ab eval "window.__toastAt = 0; window.__toastsLeft = 0; window.__toastWatch = new MutationObserver(() => { \
  if (!window.__toastAt && document.querySelector('.toast')) window.__toastAt = Date.now(); \
  if (window.__toastAt && !window.__toastsLeft && $P.toasts().length === 0) window.__toastsLeft = Date.now(); }); \
window.__toastWatch.observe(document.body, { childList: true, subtree: true, attributes: true }); true" >/dev/null
mouse_to "$P.part('toast-many')"; click
check "一下出四条：最多留三条，最早那条走了，新的在最下面" "$P.toasts().map((t) => t.textContent).join('，') === '第 2 条做完了，第 3 条做完了，第 4 条做完了'"
ab wait --fn "document.querySelectorAll('.toast').length === 3" >/dev/null 2>&1 || true; sleep 0.5
check "叠着的三条：一条在一条上面，隔 sp-8，右边对齐" "(() => { const r = $P.toasts().map((t) => t.getBoundingClientRect()); return r.every((b, i) => i === 0 || (Math.abs(b.top - r[i - 1].bottom - $P.px('--sp-8')) < 0.5 && Math.abs(b.right - r[0].right) < 0.5)); })()"
check "图标是勾的：用表示完成的绿色" "getComputedStyle($P.toasts()[0].querySelector('.icon')).color === $P.token('--c-success')"
ab wait --fn "window.__toastAt > 0 && Date.now() - window.__toastAt > 3000" >/dev/null 2>&1 || true
check "过了 3 秒还在" "$P.toasts().length === 3 || JSON.stringify({ at: window.__toastAt, left: window.__toastsLeft, now: Date.now() })"
expect "4 秒左右自己走" "(window.__toastsLeft - window.__toastAt > 3800 && window.__toastsLeft - window.__toastAt < 6000) \
|| JSON.stringify({ at: window.__toastAt, left: window.__toastsLeft, now: Date.now() })"
ab eval "window.__toastWatch.disconnect(); true" >/dev/null
toasts_gone

# 快到点了才停上去：只剩不到 1.5 秒时停上去，离开后该补足 1.5 秒
# 从提示条真出来那一刻算：页面里盯着，出来就记时间（待定 94：原来点完再另记一回，机器挤时晚记好几百毫秒，
# 再加上停上去前还要问一回位置，鼠标真停上去时提示条已过 4 秒、走了，「到了 4 秒也不走」没过）。
# 停上去的位置等它进场画完先量好，到点只挪一下鼠标；2.7 秒停上去，还剩 1.3 秒，离开后照样该补足到 1.5 秒
ab eval "window.__toastAt = 0; new MutationObserver((_, watch) => { if (document.querySelector('.toast')) { window.__toastAt = Date.now(); watch.disconnect(); } }).observe(document.body, { childList: true, subtree: true }); true" >/dev/null
mouse_to "$P.part('toast-plain')"; click
ab wait --fn "window.__toastAt > 0 && Date.now() - window.__toastAt > 1000" >/dev/null 2>&1 || true
toast_xy=$(point "$P.toasts()[0]")
ab wait --fn "Date.now() - window.__toastAt > 2700" >/dev/null 2>&1 || true
ab mouse move ${=toast_xy} >/dev/null
# 停上去它就停住不走；这一句没过是检查停晚了（提示条已经过了 4 秒），不是提示条的毛病
check "停上去时提示条还在" "$P.toasts().length === 1"
ab wait --fn "Date.now() - window.__toastAt > 4600" >/dev/null 2>&1 || true
check "鼠标停在提示条上：到了 4 秒也不走" "$P.toasts().length === 1 && Date.now() - window.__toastAt > 4500"
# 鼠标真离开的那一刻、提示条开始走的那一刻都在页面里记（待定第 94 张：原来挪开前另发一句记时间、走了以后再问一句算差，
# 机器挤时这两个来回就占掉一秒多，补足的 1.5 秒对了也算出超过 2.5 秒）。没过时印出两个时刻
ab eval "window.__toastLeft = 0; window.__toastGone = 0; \
$P.toasts()[0].addEventListener('mouseleave', () => { window.__toastLeft = Date.now(); }, { once: true }); \
window.__toastGoneWatch = new MutationObserver(() => { \
  if (window.__toastLeft && !window.__toastGone && $P.toasts().length === 0) window.__toastGone = Date.now(); }); \
window.__toastGoneWatch.observe(document.body, { childList: true, subtree: true, attributes: true }); true" >/dev/null
ab mouse move 4 4 >/dev/null
expect "鼠标离开时只剩不到 1 秒：补足 1.5 秒再走，来得及看完" "(window.__toastGone > 0 && window.__toastGone - window.__toastLeft > 1400 \
&& window.__toastGone - window.__toastLeft < 2500) || JSON.stringify({ left: window.__toastLeft, gone: window.__toastGone, now: Date.now() })"
ab eval "window.__toastGoneWatch.disconnect(); true" >/dev/null
toasts_gone

# —— 确认框
confirm_button="$P.part('confirm-button')"
mouse_to "$confirm_button"; click; sleep 0.3
check "点「彻底删除」：弹出确认框，背后压暗，标题和说明读屏念得出来" "!!$P.dialog() && $P.dialog().getAttribute('aria-modal') === 'true' && document.getElementById($P.dialog().getAttribute('aria-labelledby')).textContent === '彻底删除这条内容？' && !!document.getElementById($P.dialog().getAttribute('aria-describedby')) && getComputedStyle($P.dialog().parentElement).backgroundColor === $P.token('--c-backdrop')"
check "确认框靠左的宽框：没有圆底图标，标题和说明靠左，两个按钮靠右、取消在左（待定第 35 张：用户定方向二，不放图标）" "!$P.dialog().querySelector('svg') && getComputedStyle($P.dialog().querySelector('.confirm-title')).textAlign !== 'center' && $P.box($P.dialogButton('彻底删除')).right > $P.box($P.dialog()).right - 30 && $P.box($P.dialogButton('取消')).right < $P.box($P.dialogButton('彻底删除')).left && $P.box($P.dialogButton('取消')).width >= $P.px('--dialog-btn-min-w') - 0.5"
check "确认框在窗口正中" "Math.abs($P.box($P.dialog()).left + $P.box($P.dialog()).width / 2 - $view_w / 2) < 1 && Math.abs($P.box($P.dialog()).top + $P.box($P.dialog()).height / 2 - $view_h / 2) < 1"
check "一打开焦点在红色的「彻底删除」上" "document.activeElement === $P.dialogButton('彻底删除') && document.activeElement.dataset.variant === 'danger'"
ab press Tab >/dev/null
check "按 Tab：焦点到「取消」" "document.activeElement === $P.dialogButton('取消')"
ab press Tab >/dev/null
check "再按 Tab：回到「彻底删除」，焦点不跑出确认框" "document.activeElement === $P.dialogButton('彻底删除')"
ab press Shift+Tab >/dev/null
check "Shift+Tab 也只在两个按钮之间换" "document.activeElement === $P.dialogButton('取消')"
ab eval "window.__keysOutside = 0; document.addEventListener('keydown', () => window.__keysOutside++); 1" >/dev/null
ab press a >/dev/null
check "开着时别的快捷键都不算：按键到不了页面" "window.__keysOutside === 0"
ab eval "window.__scrollBefore = scrollY" >/dev/null
ab mouse wheel 400 >/dev/null; sleep 0.3
for k in ArrowDown PageDown End; do ab press $k >/dev/null; done; sleep 0.3
check "开着时页面滚不动：滚轮、↓、PageDown、End 都不行" "scrollY === window.__scrollBefore && !!$P.dialog()"
ab eval "$P.dialogButton('彻底删除').focus(); window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', repeat: true, bubbles: true }))" >/dev/null
check "按住 ↩ 连着来的那几下不算：确认框还开着、没删（在菜单里按 ↩ 打开它时按得久了一点）" "!!$P.dialog() && $P.part('confirm-result').textContent === '选了：还没选'"
ab press Escape >/dev/null
expect "按 Esc：取消，确认框关掉，焦点还给「彻底删除」那颗按钮" "$P.part('confirm-result').textContent === '选了：取消' && !$P.dialog() && document.activeElement === $confirm_button"
dialogs_gone
check "关掉的确认框淡出后从页面上拿掉" "!document.querySelector('.confirm-backdrop')"

mouse_to "$confirm_button"; click; sleep 0.3
mouse_away; click
check "点背后压暗的地方：不关（得选一个），焦点还在「彻底删除」上" "!!$P.dialog() && document.activeElement === $P.dialogButton('彻底删除')"
ab press Enter >/dev/null
expect "按 ↩：彻底删除，确认框关掉" "$P.part('confirm-result').textContent === '选了：彻底删除' && !$P.dialog()"
dialogs_gone

mouse_to "$confirm_button"; click; sleep 0.3
ab press Tab >/dev/null; ab press Enter >/dev/null
expect "焦点在「取消」上按 ↩：是取消，不删" "$P.part('confirm-result').textContent === '选了：取消' && !$P.dialog()"
dialogs_gone

mouse_to "$confirm_button"; click; sleep 0.3
mouse_at "$P.dialogButton('彻底删除')"; click
expect "用鼠标点「彻底删除」" "$P.part('confirm-result').textContent === '选了：彻底删除' && !$P.dialog()"
dialogs_gone

mouse_to "$P.part('toast-plain')"; click; sleep 0.3
mouse_to "$confirm_button"; click; sleep 0.3
check "确认框开着时提示条在它背后，点不到提示条" "$P.toasts().length === 1 && (() => { const r = $P.box($P.toasts()[0]); return !document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2).closest('.toast'); })()"
ab eval "$P.part('confirm-button').click()" >/dev/null; sleep 0.3
check "已经开着一个时又弹一个：前一个算取消，只剩新的那个" "$P.part('confirm-result').textContent === '选了：取消' && document.querySelectorAll('.confirm-backdrop:not([data-leaving])').length === 1"
ab press Escape >/dev/null; dialogs_gone

# —— 选择框（媒体下载第 02 张：两样都行、得选一个，样子和按键照确认框，换成强调色）
mouse_to "$P.part('choice-button')"; click; sleep 0.3
check "点「打开下载」：弹出选择框，确认的按钮是强调色、不是红的（防：补下载也画成要删东西的样子）" "$P.dialog()?.dataset.tone === 'choice' && $P.dialogButton('开始下载').dataset.variant === 'primary'"
check "数字单独排成灰底的几行，不埋在句子里：图片、视频、大小、预计用时，读屏念得出来（待定第 35 张）" "JSON.stringify([...$P.dialog().querySelectorAll('.facts-row')].map((r) => [r.querySelector('dt').textContent, r.querySelector('dd').textContent])) === JSON.stringify([['图片', '3,230 张'], ['视频', '30 个'], ['大小', '约 969 MB'], ['预计用时', '约 3 小时']]) && getComputedStyle($P.dialog().querySelector('.facts')).backgroundColor === $P.token('--c-fill') && $P.dialog().getAttribute('aria-describedby').split(' ').length === 2"
check "按钮上写的是动作：「以后再说」「开始下载」，焦点在「开始下载」上" "!!$P.dialogButton('以后再说') && document.activeElement === $P.dialogButton('开始下载')"
ab press Escape >/dev/null
expect "按 Esc：是以后再说" "$P.part('confirm-result').textContent === '选了：以后再说' && !$P.dialog()"
dialogs_gone
mouse_to "$P.part('choice-button')"; click; sleep 0.3
ab press Enter >/dev/null
expect "按 ↩：是开始下载" "$P.part('confirm-result').textContent === '选了：开始下载' && !$P.dialog()"
dialogs_gone

mouse_to "$P.part('menu-button')"; click; sleep 0.3
ab eval "$P.part('confirm-button').click()" >/dev/null; sleep 0.3
check "开着菜单时弹确认框：菜单先关掉" "$P.menus().length === 0 && !!$P.dialog()"
mouse_at "$P.dialogButton('取消')"; click
dialogs_gone
mouse_away

# —— 弹出窗口（第 1 段第 34 张工单，照新原型 入库只用键盘.js）：和 Mac 的弹出窗口一样只用键盘就能走完
mouse_to "$P.part('sheet-button')"; click
expect "点「了解更多」：从窗口顶上滑下一张弹出窗口，焦点在窗口里" "!!document.querySelector('.sheet') && document.querySelector('.sheet').contains(document.activeElement)"
ab press Tab >/dev/null; ab press Tab >/dev/null; ab press Tab >/dev/null; ab press Tab >/dev/null
check "Tab 按几下都还在窗口里（不跑到背后的页面上）" "document.querySelector('.sheet').contains(document.activeElement)"
ab press Escape >/dev/null
expect "Esc：窗口关掉，焦点回到「了解更多」" "!document.querySelector('.sheet') && $P.part('sheet-result').textContent === '按了：Esc' && document.activeElement === $P.part('sheet-button')"
mouse_to "$P.part('sheet-button')"; click
expect "再打开" "!!document.querySelector('.sheet') && document.querySelector('.sheet').contains(document.activeElement)"
# 展开收起（待定第 35 张，「了解更多」里的「详细信息」）：强调色的字、箭头朝右，空格展开、箭头转到朝下
mouse_away
check "「详细信息」先收着：里面的看不见，强调色的字，箭头朝右" "(() => { const d = document.querySelector('.sheet .disclosure'), label = d.querySelector('.disclosure-label'); return !d.open && !d.querySelector('.facts').checkVisibility() && getComputedStyle(label).color === $P.token('--c-accent') && getComputedStyle(label.querySelector('.icon')).transform === 'none'; })()"
ab eval "document.querySelector('.sheet .disclosure-label').focus()" >/dev/null
ab press Space >/dev/null
expect "焦点在「详细信息」上按空格：展开，箭头转到朝下（防：键盘打不开）" "(() => { const d = document.querySelector('.sheet .disclosure'); return d.open && d.querySelector('.facts').checkVisibility() && getComputedStyle(d.querySelector('.disclosure-label .icon')).transform !== 'none'; })()"
check "展开以后焦点还在「详细信息」上（下面按 ↩ 照旧是蓝色那颗，和 Mac 一样）" "document.activeElement === document.querySelector('.sheet .disclosure-label')"
ab press Enter >/dev/null
expect "↩：等于点右下角蓝色的那颗" "!document.querySelector('.sheet') && $P.part('sheet-result').textContent === '按了：下载'"
mouse_away
# 勾选框：整行是一个勾（公用零件 CheckRow，第 1 段第 49 张）——点字、点那个小方块都算，空格键也能勾
mouse_to "$P.part('check-box')"; click
expect "点勾选框那一行：去掉勾（白底细边，没有勾）" "$P.part('check-box').getAttribute('aria-checked') === 'false' && !$P.part('check-box').querySelector('.check-box[data-on]')"
click
expect "再点：勾上（强调色底白勾）" "$P.part('check-box').getAttribute('aria-checked') === 'true' && !!$P.part('check-box').querySelector('.check-box[data-on] svg')"
mouse_to "$P.part('check-box').querySelector('.check-box')"; click
expect "点左边那个小方块也算：去掉勾（防：只有点字才勾得上）" "$P.part('check-box').getAttribute('aria-checked') === 'false'"
ab eval "$P.part('check-box').focus()" >/dev/null
ab press Space >/dev/null
expect "焦点在这一行按空格：勾上（防：键盘用不了）" "$P.part('check-box').getAttribute('aria-checked') === 'true' && document.activeElement === $P.part('check-box')"
check "读屏念的是勾选框、勾没勾（防：念成一颗普通按钮）" "$P.part('check-box').getAttribute('role') === 'checkbox'"
check "大进度条铺满那一行、走到三成半" "(() => { const bar = $P.part('progress-lg').querySelector('.progress'), fill = bar.querySelector('i'); return bar.getBoundingClientRect().width > 200 && Math.abs(fill.getBoundingClientRect().width / bar.getBoundingClientRect().width - 0.35) < 0.02; })()"
# 状态标记（待定第 35 张：设置里不放方块图标，有状态的行左边放它）
check "状态标记：做完绿勾、暂停黄点、失败红点、没开始灰点，读屏不念（行里的字已经说了）" "(() => { const m = (s) => $P.\$('.status-mark[data-state=' + s + ']'); const dot = (s) => getComputedStyle(m(s).querySelector('.status-mark-dot')).backgroundColor; return getComputedStyle(m('done').querySelector('.icon')).color === $P.token('--c-success') && dot('attention') === $P.token('--c-warning') && dot('failed') === $P.token('--c-danger') && dot('idle') === $P.token('--c-text-3') && ['done', 'busy', 'attention', 'failed', 'idle'].every((s) => m(s).getAttribute('aria-hidden') === 'true'); })()"
check "在做的进度圈就是这一行的进度：读屏念几成，强调色画到六成" "(() => { const r = $P.\$('.status-mark[data-state=progress]'); const done = r.querySelector('.status-ring-done'); return r.getAttribute('role') === 'progressbar' && r.getAttribute('aria-valuenow') === '60' && !!r.getAttribute('aria-label') && done.getAttribute('stroke-dasharray') === '60 100' && getComputedStyle(done).stroke === $P.token('--c-accent'); })()"
check "几种标记占的那一格一样宽（设置里一列对齐）" "$P.\$\$('.status-mark').length === 6 && $P.\$\$('.status-mark').every((m) => Math.round(m.getBoundingClientRect().width) === $P.px('--status-mark'))"
mouse_away

# —— 减少动态效果（第 1 段第 40 张工单，DESIGN.md「动效」：位移一律改成淡入淡出）：零件出现、消失、挪位置时只变透明度，没有位移和缩放。
# 从这里起页面上每放一个动画（CSS 动画、过渡、.animate()）都看一眼关键帧，看里面有没有 transform；会滑的过渡（悬停说明、分段的滑块、开关的圆点）看过渡里有没有位移
ab set media light reduced-motion >/dev/null
expect "后台浏览器照系统开了「减少动态效果」来" "matchMedia('(prefers-reduced-motion: reduce)').matches"
ab eval "(() => { window.__moved = []; if (window.__watchMoves) return true; window.__watchMoves = true; const moved = (a) => (a.effect?.getKeyframes?.() ?? []).some((f) => [f.transform, f.scale, f.translate].some((v) => v && v !== 'none')); const note = (a, name) => { if (moved(a)) window.__moved.push((a.effect.target?.className || '?') + ':' + name); }; for (const type of ['animationstart', 'transitionrun']) document.addEventListener(type, (e) => { for (const a of e.target.getAnimations()) if ((a.animationName ?? a.transitionProperty) === (e.animationName ?? e.propertyName)) note(a, e.animationName ?? e.propertyName); }, true); const plain = Element.prototype.animate; Element.prototype.animate = function (...args) { const a = plain.apply(this, args); note(a, 'animate()'); return a; }; return true; })()" >/dev/null
moved_report() { print -r -- "  动了位置的：$(ab eval 'JSON.stringify(window.__moved)')"; }
mouse_to "$P.part('menu-button')"; click; sleep 0.3
ab press ArrowDown >/dev/null; ab press ArrowDown >/dev/null; ab press ArrowDown >/dev/null; ab press ArrowRight >/dev/null; sleep 0.3
check "开菜单、再开下一级：两层都出来了" "$P.menus().length === 2"
ab press Escape >/dev/null; ab press Escape >/dev/null; menus_gone
check "菜单和下一级菜单出现、消失只淡入淡出，不从小放大（防：开了减少动态效果还在弹）" "window.__moved.filter((m) => m.includes('menu')).length === 0" || { moved_report; false; }
toasts_gone
# 等两条都出来再往下（机器挤时第二下点了以后半秒还没画出来，只看一眼会误报，待定第 98 张）。
# 判的是「两条同时在过」（页面里一直数着最多同时几条），不是「判的那一刻还是两条」：一条只停 4 秒，
# 机器挤时两下点得隔了三秒多，两条只同时在一小会儿，问一回的工夫就错过了（待定第 186 张：most 是 2、now 空）。
# 没过时印出最多同时有过几条、现在剩的几条写的什么：分得清是第二条没出来，还是第一条走早了
ab eval "window.__toastMost = 0; window.__toastWatch = new MutationObserver(() => { window.__toastMost = Math.max(window.__toastMost, $P.toasts().length); }); \
window.__toastWatch.observe(document.body, { childList: true, subtree: true, attributes: true }); true" >/dev/null
mouse_to "$P.part('toast-undo')"; click; sleep 0.3
mouse_to "$P.part('toast-plain')"; click; sleep 0.5
expect "两条提示条叠起来" "Math.max(window.__toastMost, $P.toasts().length) >= 2 || JSON.stringify({ most: window.__toastMost, \
now: [...document.querySelectorAll('.toast')].map((t) => [t.textContent, t.dataset.leaving ?? '']) })"
ab eval "window.__toastWatch.disconnect(); true" >/dev/null
check "提示条进来时不往上滑，叠起来时前一条不往上挪，只淡入（防：开了减少动态效果还在滑）" "window.__moved.filter((m) => m.includes('toast')).length === 0" || { moved_report; false; }
# 等它们自己走，不按 Esc：没有菜单、确认框接着 Esc 时，后台浏览器按了 Esc 以后就不再出新的一帧，后面要等帧的一步会卡住（和零件无关，main 上一样）
toasts_gone
mouse_to "$P.part('confirm-button')"; click; sleep 0.4
check "确认框出来了" "!!$P.dialog()"
mouse_at "$P.dialogButton('取消')"; click; dialogs_gone
check "确认框出现只淡入，白块不从小弹到原样" "window.__moved.filter((m) => m.includes('confirm')).length === 0" || { moved_report; false; }
check "一路下来放过的动画里都没有位移和缩放" "window.__moved.length === 0" || { moved_report; false; }
check "处理中的小点呼吸时只变淡、不缩放" "(() => { const dot = $P.\$('.status-dot[data-state=\"running\"]'); const frames = dot.getAnimations().flatMap((a) => a.effect.getKeyframes()); return frames.length > 0 && frames.every((f) => !f.transform || f.transform === 'none') && frames.some((f) => f.opacity !== undefined); })()"
slides="(el) => { const t = getComputedStyle(el).transitionProperty; return /transform|translate|left|(^|, )all/.test(t) ? t : ''; }"
check "悬停说明只淡入淡出：收着时不往上下错开，过渡里没有位移" "(() => { const el = document.createElement('div'); el.className = 'tooltip'; document.body.append(el); const ok = getComputedStyle(el).transform === 'none' && ($slides)(el) === ''; el.remove(); return ok; })()"
check "分段切换的滑块不滑过去，直接换到点的那一格" "($slides)($P.\$('.segmented-lens')) === ''"
check "开关的白圆点不滑过去，直接换到另一头（底色照样渐变）" "($slides)($P.\$('.switch-knob')) === '' && /background-color/.test(getComputedStyle($P.\$('.switch')).transitionProperty)"
ab set media light >/dev/null
expect "检查完关掉「减少动态效果」，后面的检查照常有动效" "!matchMedia('(prefers-reduced-motion: reduce)').matches"
check "关掉以后：菜单照常从小放大（防：减少动态效果的那份漏到平时）" "(() => { const el = document.createElement('div'); el.className = 'menu'; el.dataset.placed = ''; document.body.append(el); const name = getComputedStyle(el).animationName; el.remove(); return name === 'menu-in'; })()"
no_page_errors "设计规范页"
