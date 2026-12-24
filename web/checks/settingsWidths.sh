# 网页检查：设置在各种窗口宽度下（browserCheck.sh 拼进来跑，自己开页；从 settingsPage.sh 分出来，两份能放在两台机器上同时跑）：
# 侧栏收起和浮出、窄到放不下时怎么让；灰色分组块里的控件一页一页看；减少动态效果；外框重开网页落回原来那一页。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page
enter_settings 资料库
expect "进了设置的资料库（检查自己的准备）" "$T.title() === '资料库' && !!$T.row('导出到')"
move_to() { local xy; xy=$(ab eval "$1"); xy=${xy//\"/}; ab mouse move ${=xy} >/dev/null; }
pages=(收集 浏览器插件 iPhone Telegram 'GitHub 星标' 'AI 功能' 模型 资料库 备份 统计 '给其他 AI 用' 外观 快捷键 关于)
fits=$(ab eval "$T.px('--win-inset') + $T.px('--sidebar-w') + $T.px('--panel-gap') + $T.px('--block-inset') + $T.px('--settings-min-w')")
# 到 $2 那一页，画好、停稳了看有没有伸出去的；$1 是现在多宽
fits_in() {
  checks "await $T.goPage('$2')" "$1、$2：不横着滚，字、按钮、下拉框不伸出卡片、不叠在一起" "$T.overflow().length === 0 || JSON.stringify($T.overflow())"
}

# —— 各种窗口宽度、侧栏收起和浮出
if section 1 从宽到窄; then
for width in 1280 1000 720; do
  ab set viewport $width 800 >/dev/null
  for page in 收集 浏览器插件 资料库 关于; do
    fits_in "$width 宽" $page
  done
done
# 窄到侧栏开着放不下设置那一栏（settings-min-w，2026-12-05 用户定 600）：侧栏自己收起，宽回来自己出来（待定第 77 张）
ab set viewport $fits 800 >/dev/null
expect "$fits 宽：侧栏开着、设置那一栏正好是设置最窄（settings-min-w）" "$T.\$('.win').dataset.sidebar === 'open' && $T.box($T.\$('.list-pane')).width === $T.px('--settings-min-w')"
for page in 'AI 功能' 模型; do
  checks "await $T.goPage('$page')" \
    "设置那一栏最窄时，$page：选模型的下拉框、「使用 ChatGPT 登录」还在文字右边（防：挤到 400 时掉到文字下面，说明折成三行）" \
    "!$T.dropped().some((name) => /翻译|校对|ChatGPT/.test(name)) || JSON.stringify($T.dropped())"
done
for page in $pages; do fits_in "侧栏开着时设置那一栏最窄" $page; done
no_page_errors "设置：从宽到窄"
fi

if section 2 最窄的窗口、侧栏收起和浮出; then
ab set viewport $fits 800 >/dev/null
expect "$fits 宽：侧栏开着（检查自己的准备）" "$T.\$('.win').dataset.sidebar === 'open' && $T.box($T.\$('.list-pane')).width === $T.px('--settings-min-w')"
ab set viewport $((fits - 1)) 800 >/dev/null
expect "再窄 1：侧栏自己收起，设置铺满那一栏（防：设置挤成一格一格）" "$T.\$('.win').dataset.sidebar === 'closed' && $T.box($T.\$('.list-pane')).width > $T.px('--settings-min-w')"
ab set viewport 520 800 >/dev/null
card="$T.box($T.\$('.settings .set-card')).width"
expect "520 宽（最窄）：侧栏还收着，设置铺满那一栏" "$T.\$('.win').dataset.sidebar === 'closed' && $card >= 520 - 2 * $T.px('--sp-32') - 3 * $T.px('--win-inset')"
for page in $pages; do fits_in "520 宽、侧栏收着" $page; done
check "侧栏收着时「‹ 返回」挪到工具栏，写着回哪一页" "$T.visible($T.\$('.tb-setback button')) && $T.\$('.tb-setback button').getAttribute('aria-label') === '返回 全部推文'"
ab eval "$T.key('KeyS', 'ß', { altKey: true })" >/dev/null
expect "放不下时按 ⌥⌘S：侧栏浮在上面，里面是设置的分页" "$T.\$('.win').dataset.sidebar === 'closed' && $T.\$('.win').dataset.peek === 'in' && $T.navGroups().length === 4"
ab eval "$T.tab('模型').click()" >/dev/null
expect "在浮着的侧栏里选一页：到那一页，侧栏收回" "$T.title() === '模型' && !$T.\$('.win').dataset.peek"
move_to "'480 400'"
move_to "'2 400'"
expect "侧栏收起时鼠标停在窗口最左边：浮出来的侧栏里也是设置的分页" "$T.\$('.win').dataset.peek === 'in' && $T.navGroups().length === 4"
move_to "'480 400'"
expect "鼠标离开：浮出来的侧栏收回" "!$T.\$('.win').dataset.peek"
ab set viewport 1440 900 >/dev/null
expect "拉回 1440：侧栏自己回来（收起是窗口窄了，不是你收的），分组块照样 800 宽" "$T.\$('.win').dataset.sidebar === 'open' && Math.round($T.box($T.\$('.settings .set-card')).width) === 800"
ab eval "$T.key('KeyS', 'ß', { altKey: true })" >/dev/null
expect "1440 宽按 ⌥⌘S 收起侧栏：分组块照样 800 宽" "$T.\$('.win').dataset.sidebar === 'closed' && Math.round($T.box($T.\$('.settings .set-card')).width) === 800"
ab set viewport 680 800 >/dev/null
ab set viewport 1440 900 >/dev/null
expect "自己收的拉窄再拉回来：侧栏还收着（防：把你收起的当成窗口窄了收的，宽回来又冒出来）" "$T.\$('.win').dataset.sidebar === 'closed'"
ab eval "$T.key('KeyS', 'ß', { altKey: true })" >/dev/null
expect "再按 ⌥⌘S 侧栏回来，分组块还是 800 宽" "$T.\$('.win').dataset.sidebar === 'open' && Math.round($T.box($T.\$('.settings .set-card')).width) === 800"

no_page_errors "设置：最窄的窗口、侧栏收起和浮出"
fi

if section 3 灰块里的控件、减少动态效果、重开网页; then
# —— 灰色分组块里的控件（待定第 70 张）：一页一页看。下拉框、输入框、次要按钮都是白底带轻影（DESIGN.md「骨架」：灰上不叠灰）；下拉框的箭头贴右边
ab eval "(async () => {
  const white = (el) => { const s = getComputedStyle(el); return s.backgroundColor === 'rgb(255, 255, 255)' && s.boxShadow === $T.shadow('--sh-control'); };
  const seen = window.__ingroup = { wrong: [], arrow: [], select: 0, input: 0 };
  await $T.eachPage((page) => {
  const at = (el) => page + '：' + (el.closest('[data-row]')?.dataset.row ?? el.textContent);
  for (const el of $T.\$\$('.set-card .select, .set-card .text-input, .set-card .button[data-variant=secondary]')) {
  if (!el.getBoundingClientRect().width) continue;
  if (!white(el)) seen.wrong.push(at(el));
  if (el.matches('.text-input')) seen.input += 1;
  if (!el.matches('.select')) continue; seen.select += 1;
  const gap = el.getBoundingClientRect().right - el.querySelector('.icon').getBoundingClientRect().right;
  if (Math.abs(gap - $T.px('--sp-8')) > 0.5) seen.arrow.push(at(el) + ' ' + gap); } });
  return true; })()" >/dev/null
ingroup_report() { print -r -- "  当时：$(ab eval 'JSON.stringify(window.__ingroup)')"; }
check "每一页都看到了下拉框、输入框（检查自己的准备）" "window.__ingroup.select >= 5 && window.__ingroup.input >= 2" || { ingroup_report; false; }
check "灰块里的下拉框、输入框、次要按钮都是白底带轻影（防：灰上叠灰，看不出是能点的）" "window.__ingroup.wrong.length === 0" || { ingroup_report; false; }
check "下拉框的箭头都贴右边（防：跟着文字走，一列箭头对不齐）" "window.__ingroup.arrow.length === 0" || { ingroup_report; false; }
# 行间细线画在自己那一行的顶上（待定第 71 张）：一页一页量，画线的那一段要自己定位，不然线跑到页面最顶上；接着上一行说的（滑块、三步）不画
ab eval "(async () => {
  const seen = window.__lines = { wrong: [], plain: [], count: 0 };
  await $T.eachPage((page) => {
  for (const el of $T.\$\$('.set-card > * + *, .set-source + .set-source')) {
  if (!el.getBoundingClientRect().width) continue;
  if (getComputedStyle(el, '::before').content === 'none') { seen.plain.push(page + '：' + el.className); continue; }
  seen.count += 1;
  if (getComputedStyle(el).position === 'static') seen.wrong.push(page + '：' + (el.dataset.row ?? el.className)); } });
  return true; })()" >/dev/null
check "每一页都看到了行间细线（检查自己的准备）" "window.__lines.count >= 10" || { print -r -- "  当时：$(ab eval 'JSON.stringify(window.__lines)')"; false; }
check "每一段的细线都画在自己顶上（防：Telegram 三步的那条线跑到页面最顶上）" \
  "window.__lines.wrong.length === 0" || { print -r -- "  当时：$(ab eval 'JSON.stringify(window.__lines)')"; false; }
check "滑块、Telegram 的三步上面不画线（防：线从滑块的圆钮上穿过去）" \
  "window.__lines.plain.length >= 3 && window.__lines.plain.every((name) => /set-slider|set-tg/.test(name))" \
  || { print -r -- "  当时：$(ab eval 'JSON.stringify(window.__lines)')"; false; }
enter_entrance Telegram
expect "到 Telegram 那一页（检查自己的准备）" "$T.title() === 'Telegram 机器人' && !!$T.\$('.set-tg-form .button')"
check "「连接」按钮和左边的输入框中线对齐（防：高低差 2 像素）" "(() => {
  const mid = (el) => { const r = $T.box(el); return (r.top + r.bottom) / 2; };
  return Math.abs(mid($T.\$('.set-tg-form .button')) - mid($T.\$('.set-tg-form .text-input'))) < 0.25;
})()"
ab eval "$T.tab('AI 功能').click()" >/dev/null
expect "到 AI 功能（检查自己的准备）" "$T.title() === 'AI 功能' && !!$T.row('翻译')?.querySelector('.select')"
pick="$T.row('翻译').querySelector('.select')"
over="getComputedStyle($pick).backgroundImage"
move_to "$T.center($pick)"
expect "鼠标放上去（检查自己的准备）" "$pick.matches(':hover') && $over.includes($T.color('--c-hover'))"
ab mouse down >/dev/null
expect "灰块里的下拉框按下比悬停再深一层（防：按了没反馈）" "$pick.matches(':active') && $over.includes($T.color('--c-press'))"
ab mouse up >/dev/null
expect "松开就打开菜单（检查自己的准备）" "$pick.getAttribute('aria-expanded') === 'true'"
ab press Escape >/dev/null
expect "Esc 收起菜单（检查自己的准备）" "$pick.getAttribute('aria-expanded') !== 'true'"
ab mouse move 4 4 >/dev/null

# —— 减少动态效果：空间条不滑
ab set media light reduced-motion >/dev/null
expect "后台浏览器照系统开了「减少动态效果」来" "matchMedia('(prefers-reduced-motion: reduce)').matches"
ab eval "$T.tab('资料库').click()" >/dev/null
expect "空间的分段条变宽变窄不带动画" "!!$T.\$('.set-store-bar > i') && $T.css($T.\$('.set-store-bar > i'), 'transitionDuration') === '0s'"
ab set media light >/dev/null
expect "检查完关掉「减少动态效果」" "!matchMedia('(prefers-reduced-motion: reduce)').matches"
no_page_errors "设置"

# —— 网页进程被系统关掉（内存紧的时候），外框带 ?reopened 重开网页（待定第 144 张）：回到原来那一页、设置的同一栏；平常打开照旧是首页
ab eval "$T.tab('快捷键').click()" >/dev/null
expect "到设置「快捷键」" "$T.title() === '快捷键'"
ab open "http://127.0.0.1:$port/web/index.html?reopened" >/dev/null
ab wait --fn "window.__fakeShell?.loaded === true && !!document.querySelector('.win')" >/dev/null 2>&1 || true
ab eval "$(cat $here/settingsHelpers.js)" >/dev/null
expect "外框重开网页：还在设置「快捷键」（防：正在设置里，忽然回到推文列表）" "$T.title() === '快捷键' && !!$T.\$('.settings[data-tab=\"快捷键\"]')"
check "地址里的 ?reopened 读完就去掉（防：以后再整页重开也当成外框重开的，落不回首页）" "!new URLSearchParams(location.search).has('reopened')"
ab eval "$T.\$('.sb [data-leave]').click()" >/dev/null
expect "重开以后点「返回」：回到首页的推文列表（防：没有上一页可退，卡在设置里）" "!document.querySelector('.settings') && !!$T.\$('.item-row')"
ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
expect "又进设置" "!!document.querySelector('.settings')"
ab open "http://127.0.0.1:$port/web/index.html" >/dev/null
ab wait --fn "window.__fakeShell?.loaded === true && !!document.querySelector('.win')" >/dev/null 2>&1 || true
ab eval "$(cat $here/settingsHelpers.js)" >/dev/null
expect "平常打开（不带 ?reopened）：照旧落在首页的推文列表（防：himind 重新打开也回到上回那一页）" "!document.querySelector('.settings') && !!$T.\$('.item-row')"
no_page_errors "外框重开网页"
fi
