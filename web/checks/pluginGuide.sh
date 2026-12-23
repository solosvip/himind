# 网页检查：安装浏览器插件的引导（插件跟着himind走第 04 张；browserCheck.sh 拼进来跑，自己开页）。
# 第一次打开选好资料库、插件没连上时出第二屏：三步按钮真的叫外框办（打开扩展程序页、在访达中显示），没装 Chrome 时写原因；
# 插件报到后自己翻到「插件已连接」，「开始使用」进主界面；「稍后再装」也进主界面（插件已经连着就跳过这一屏，在 firstRun.sh）。
# 设置「收集」里插件那一页的「安装引导」打开同一屏，Esc、「完成」回到设置；「版本」那一行要重装时也有这个按钮，打开时不一上来就说已连接。
# 窗口最小（520×400）不挤坏、不横着溢出；减少动态效果时示意图停住不动。每个 ✓ 后面写着它防什么问题。
G="document.querySelector('.guide')"
gbutton() { print -r -- "[...($G?.querySelectorAll('button') ?? [])].find((b) => b.textContent === '$1')"; }
gtitle="($G?.querySelector('.guide-title')?.textContent ?? '')"
sent() { print -r -- "window.__fakeShell.sent.filter((m) => m.type === '$1')"; }
never="{ seenAt: null, savedAt: null, bundled: '0.4.6' }"
here_now="{ seenAt: new Date().toISOString(), savedAt: null, version: '0.4.6', bundled: '0.4.6' }"

# —— 第一次打开，插件没连上：一步一步装好
ab set viewport 1280 800 >/dev/null
ab open "http://127.0.0.1:$port/web/index.html?first" >/dev/null
ab wait --fn "window.__fakeShell?.loaded === true && !!document.querySelector('.first-run')" >/dev/null 2>&1 || true
ab eval "window.__fakeShell.settings.plugin = $never" >/dev/null
ab eval "[...document.querySelectorAll('.first-run button')].find((b) => b.textContent === '继续').click()" >/dev/null
expect "选好资料库、插件没连上：出第二屏装插件，主界面不出（防：第一次打开的人不知道还要装插件，存不了推文）" \
  "!!$G && !document.querySelector('.win') && $G.dataset.step === '0'"
check "第 1 步：标题、三步进度停在第一步，主按钮「打开扩展程序页」，右上角「稍后再装」（防：不知道这一步做什么、找不到出路）" \
  "$gtitle === '打开 Chrome 的扩展程序页' && $G.querySelector('.step-bar-step[data-state=on]')?.textContent.includes('打开扩展程序页') && \
  $(gbutton 打开扩展程序页)?.dataset.variant === 'primary' && !!$(gbutton 稍后再装)"
check "示意图是一张画：读屏不念、点不了（防：用户以为在这一屏里操作，用户 2026-12-07 定的）" \
  "$G.querySelector('svg.ill')?.getAttribute('aria-hidden') === 'true' && getComputedStyle($G.querySelector('svg.ill')).pointerEvents === 'none'"
check "后面的界面点不到、焦点在这一屏里（防：Tab 走到后面看不见的按钮上）" "document.getElementById('root').inert && $G.contains(document.activeElement)"

ab eval "window.__fakeShell.chromeMissing = true; $(gbutton 打开扩展程序页).click()" >/dev/null
expect "没装 Chrome：说明下面写原因，还在第 1 步，多一个「下一步」能接着看（防：点了没反应，用户不知道为什么）" \
  "$G.querySelector('.guide-problem')?.textContent === '没有找到 Google Chrome。插件装在 Chrome 里，请先安装 Chrome。' && $G.dataset.step === '0' && !!$(gbutton 下一步)"
ab eval "window.__fakeShell.chromeMissing = false; $(gbutton 打开扩展程序页).click()" >/dev/null
expect "点「打开扩展程序页」：叫外框让 Chrome 打开 chrome://extensions，翻到第 2 步，原因不留着（防：按钮只是摆设、要用户自己敲地址）" \
  "$(sent chrome).at(-1)?.url === 'chrome://extensions' && $G.dataset.step === '1' && !$G.querySelector('.guide-problem')"
check "第 2 步：打开开发者模式，「上一步」「下一步」（防：开关没打开就拖，Chrome 不认）" \
  "$gtitle === '打开右上角的「开发者模式」' && !!$(gbutton 上一步) && $(gbutton 下一步)?.dataset.variant === 'primary'"
ab eval "$(gbutton 下一步).click()" >/dev/null
expect "第 3 步：把插件文件夹拖进扩展程序页，示意图多一扇访达，写着正在等插件连上（防：不知道拖什么、拖到哪）" \
  "$G.dataset.step === '2' && $gtitle === '把插件文件夹拖进扩展程序页' && !!$G.querySelector('.ill-finder') && !!$G.querySelector('.guide-wait')"
check "示意图里的插件卡片写的是 himind 带的那一版（防：画着一个过时的版本号）" "$G.querySelector('.ill-mine')?.textContent.includes('0.4.6')"
check "从没连过插件：不叫人先移除旧的（防：第一次装的人去找一个不存在的插件）" "!$G.querySelector('.guide-desc').textContent.includes('移除')"
ab eval "$(gbutton 在访达中显示).click()" >/dev/null
expect "点「在访达中显示」：叫外框在访达里选中插件文件夹（防：用户不知道插件放在哪）" "$(sent reveal).filter((m) => m.what === 'plugin').length === 1"

ab eval "window.__fakeShell.settings.plugin = $here_now" >/dev/null
expect "插件报到了：几秒内自己翻到「插件已连接」，三步都打勾，按钮变「开始使用」，「稍后再装」收起（防：装好了还让人干等、不知道成没成）" \
  "$G?.dataset.step === 'done' && $gtitle === '插件已连接' && $G.querySelectorAll('.step-bar-step[data-state=done]').length === 3 && \
  $(gbutton 开始使用)?.dataset.variant === 'primary' && !$(gbutton 稍后再装)"
ab eval "$(gbutton 开始使用).click()" >/dev/null
expect "点「开始使用」：进主界面、列表有东西，后面不再点不到（防：引导关了主界面还是死的）" \
  "!$G && !!document.querySelector('.win') && document.querySelectorAll('.item-row').length > 0 && !document.getElementById('root').inert"
no_page_errors "第一次打开装插件"

# —— 第一次打开，稍后再装
ab open "http://127.0.0.1:$port/web/index.html?first" >/dev/null
ab wait --fn "window.__fakeShell?.loaded === true && !!document.querySelector('.first-run')" >/dev/null 2>&1 || true
ab eval "window.__fakeShell.settings.plugin = $never" >/dev/null
ab eval "[...document.querySelectorAll('.first-run button')].find((b) => b.textContent === '继续').click()" >/dev/null
expect "又是第二屏" "!!$G && $G.dataset.step === '0'"
ab eval "$(gbutton 稍后再装).click()" >/dev/null
expect "点「稍后再装」：进主界面（防：不想现在装的人被拦在门口）" "!$G && !!document.querySelector('.win') && !document.getElementById('root').inert"
no_page_errors "第一次打开稍后再装"

# —— 设置里打开：从没装
open_settings_page
ab eval "$T.settings().plugin = $never; window.__fakeShell.command('openSettings')" >/dev/null
expect "进了设置" "!!$T.tab('收集')"
enter_entrance 浏览器插件
expect "从没装：插件那一行写「未安装」，右边主按钮「安装引导」，没有一步步的安装方法（防：还叫人去 himind 的代码文件夹找插件）" \
  "$T.row('插件')?.dataset.state === 'never' && $T.row('插件').querySelector('.set-desc')?.textContent === '未安装' && \
  $T.row('插件').querySelector('button')?.textContent === '安装引导' && $T.row('插件').querySelector('button').dataset.variant === 'primary' && !$T.group('怎么装')"
# 用键盘点：Tab 到按钮上按 ↩（鼠标点按钮在 Mac 上不给按钮焦点，关上时没有要还的）
ab eval "$T.row('插件').querySelector('button').focus()" >/dev/null
ab press Enter >/dev/null
expect "点「安装引导」：铺满窗口打开同一屏，从第 1 步开始，后面的设置点不到（防：设置里另有一套说法）" \
  "$G?.dataset.step === '0' && document.getElementById('root').inert && \
  (() => { const r = $G.getBoundingClientRect(); return !r.left && !r.top && r.width === innerWidth && r.height === innerHeight; })()"
expect "顶上那一条整条拿来拖窗口：后面设置的按钮不报给外框（防：点引导顶上的空白，点到看不见的「返回」）" "$(sent controls).at(-1)?.rects.length === 0"
ab press Escape >/dev/null
expect "按 Esc：引导关上、还在设置的浏览器插件页（不是退出设置），焦点回到「安装引导」（防：Esc 一下连设置都退了）" \
  "!$G && $T.title() === 'Chrome 插件「保存一切」' && document.activeElement === $T.row('插件').querySelector('button') && !document.getElementById('root').inert"
expect "关上以后设置的按钮又报给外框（防：引导关了顶上的按钮点不了）" "$(sent controls).at(-1)?.rects.length > 0"
ab eval "$T.row('插件').querySelector('button').click()" >/dev/null
expect "再打开一次" "$G?.dataset.step === '0'"
ab eval "$T.settings().plugin = $here_now" >/dev/null
expect "插件连上了：翻到「插件已连接」，按钮写「完成」（防：在设置里打开的也写「开始使用」）" "$gtitle === '插件已连接' && !!$(gbutton 完成) && !$(gbutton 开始使用)"
ab eval "$(gbutton 完成).click()" >/dev/null
expect "点「完成」：回到设置，插件那一行「已连接」、不再有「安装引导」（防：装好了还劝人装）" \
  "!$G && $T.row('插件')?.dataset.state === 'connected' && !$T.row('插件').querySelector('button')"

# —— 设置里打开：不是从 himind 的插件文件夹装的，要重装
ab eval "$T.settings().plugin = { seenAt: new Date().toISOString(), savedAt: null, version: '0.4.6', bundled: '0.4.7', stuck: true }" >/dev/null
expect "「版本」那一行：版本号旁边放「安装引导」（防：说了请重新安装，却不给路）" \
  "$T.row('版本')?.querySelector('.set-val')?.textContent === '0.4.6' && $T.row('版本').querySelector('button')?.textContent === '安装引导'"
ab eval "$T.row('版本').querySelector('button').click()" >/dev/null
expect "打开引导：插件连着也不说已连接，停在第 1 步（防：要重装的一打开就是「插件已连接」，重装不了）" "$G?.dataset.step === '0'"
ab eval "$(gbutton 打开扩展程序页).click()" >/dev/null
expect "第 2 步" "$G?.dataset.step === '1'"
ab eval "$(gbutton 下一步).click()" >/dev/null
expect "以前连过插件：第 3 步先叫人移除原来那个（防：扩展程序页上装出两个「himind 保存一切」）" "$G.dataset.step === '2' && $G.querySelector('.guide-desc').textContent.includes('先点它的「移除」')"

# —— 窗口最小
ab set viewport 520 400 >/dev/null
check "窗口最小（520×400）：示意图不比令牌窄、不横着溢出（防：窄窗口里挤坏、要左右拖着看）" \
  "(() => { const stage = $G.querySelector('.guide-stage').getBoundingClientRect(); \
  const least = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--guide-stage-min')); \
  return $G.scrollWidth <= $G.clientWidth && stage.width >= least - 1 && stage.right <= innerWidth; })()"
check "窄：三步只写正在的那一步的名字，排成一行（防：每一步的名字折成两行）" \
  "(() => { const steps = [...$G.querySelectorAll('.step-bar-step')], tops = new Set(steps.map((s) => Math.round(s.getBoundingClientRect().top))); \
  const named = steps.filter((s) => s.querySelector('.step-bar-name').getClientRects().length); \
  return tops.size === 1 && named.length === 1 && named[0].dataset.state === 'on'; })()"
check "窄：按钮挪到说明下面靠右，说明占满一栏（防：说明被按钮挤成窄窄一条）" \
  "(() => { const text = $G.querySelector('.guide-text').getBoundingClientRect(), acts = $G.querySelector('.guide-acts').getBoundingClientRect(), \
  cap = $G.querySelector('.guide-cap').getBoundingClientRect(); \
  return acts.top >= text.bottom && Math.round(acts.right) === Math.round(cap.right) && Math.round(text.width) === Math.round(cap.width); })()"
ab set viewport 1280 800 >/dev/null

# —— 减少动态效果
ab set media light reduced-motion >/dev/null
expect "后台浏览器照系统开了「减少动态效果」来" "matchMedia('(prefers-reduced-motion: reduce)').matches"
check "减少动态效果：示意图里的动作停住，停在拖进去以后那一帧（防：系统说了少动，鼠标还在来回拖）" \
  "(() => { const all = $G.querySelector('svg.ill').getAnimations({ subtree: true }); return all.length > 0 && all.every((a) => a.playState === 'paused'); })()"
ab set media light >/dev/null
expect "检查完关掉「减少动态效果」" "!matchMedia('(prefers-reduced-motion: reduce)').matches"
ab press Escape >/dev/null
expect "关上引导" "!$G"
no_page_errors "设置里的安装引导"
