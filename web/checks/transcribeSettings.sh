# 网页检查：设置「AI 功能」里的「视频转写」一组（视频转文字第 01 张；browserCheck.sh 拼进来跑，
# 用 lib/settingsPage.zsh 的 open_settings_page 开页、它装的 $T 和 aiModelsHelpers.js 的 $A）。
# 看：新装是「先不转」、服务那一行写还没填；选「网上的」还没填时直接弹出填的窗口，取消还是先不转；测试不通的那一项标红、原因写在框下面，
# 改了就不红了；存了才算选上，提示条说能转了；「设置」再打开是存着的、密钥留空不动；什么时候转（第 04 张）默认自己点、改成马上转、
# 在窗口里改服务不动它；转完整理（第 05 张）默认关着、打开存上、没分模型时说去功能分配选、分了说整理稿在上；
# 外文的转完翻成中文（待定第 29 张）默认关着、在整理下面、打开存上、写用哪个模型翻、不用模型时说去功能分配选；改回先不转；
# 本机模型（第 03 张）写多大、转一分钟约多久，没下好也选得上、说差什么，「下载并使用」一下选上、开始下、下好就能转，关着说去打开；
# YouTube 工具（YouTube这条线第 08 张）下载、检查更新、更新没成；后台没开点不了。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page
ab eval "$(cat $here/aiModelsHelpers.js)" >/dev/null
enter_settings 'AI 功能'
G=window.__fakeShell.settings.transcribe
group="$T.\$('.settings [data-group=\"视频转文字\"]')"
engine="$T.\$('.settings [data-row=\"用什么转\"] .select')"
service="($T.\$('.settings [data-row=\"网上的语音识别服务\"] .set-desc')?.textContent ?? '')"
setup="$T.\$('.settings [data-row=\"网上的语音识别服务\"] .button')"
when="$T.\$('.settings [data-row=\"什么时候转\"] .select')"
whenDesc="($T.\$('.settings [data-row=\"什么时候转\"] .set-desc')?.textContent ?? '')"
tidy="$T.\$('.settings [data-row=\"转完整理\"] [role=switch]')"
tidyDesc="($T.\$('.settings [data-row=\"转完整理\"] .set-desc')?.textContent ?? '')"
translate="$T.\$('.settings [data-row=\"转完翻译\"] [role=switch]')"
translateDesc="($T.\$('.settings [data-row=\"转完翻译\"] .set-desc')?.textContent ?? '')"
engineDesc="($T.\$('.settings [data-row=\"用什么转\"] .set-desc')?.textContent ?? '')"
local="($T.\$('.settings [data-row=\"本机模型\"] .set-desc')?.textContent ?? '')"
localButton="$T.\$('.settings [data-row=\"本机模型\"] .button')"
asr=window.__fakeShell.local.models.asr
# 去一下「模型」再回来（那一组重新要一回）：两下分开点，挨着点页面只画一回、那一组不重新要
reopen() {
  ab eval "$T.tab('模型').click()" >/dev/null
  expect "（检查自己的准备）去一下「模型」" "$T.title() === '模型'"
  ab eval "$T.tab('AI 功能').click()" >/dev/null
}
bad="$A.\$\$('.sheet [data-invalid]').map((one) => one.dataset.field).join()"
expect "「AI 功能」页有「视频转写」一组：新装是先不转，服务那一行写还没填（防：不知道去哪设、设没设）" "!!$group && $engine.textContent.includes('不使用') && $service === '未设置'"
check "开始时机：新装是「手动」，说明里写怎么点（防：一装上就自己往服务那边送、花钱）" "$when.textContent.includes('手动') && $whenDesc === '在详情或列表的「更多」菜单中点「转写」' && $G.when === 'manual'"
check "开始时机的下拉框在说明右边、同一行，没被挤到下一行（待定第 29 张；防：说明太长把下拉框挤下去）" "(() => { const row = $T.\$('.settings [data-row=\"什么时候转\"]'), desc = row.querySelector('.set-desc').getBoundingClientRect(), pick = row.querySelector('.select').getBoundingClientRect(); return pick.left >= desc.right && pick.top < desc.bottom; })()"

# —— 选「网上的」：还没填，直接弹出填的窗口；取消还是先不转
ab eval "$engine.click()" >/dev/null
expect "用什么转的下拉：先不转、本机模型、在线语音识别服务" "$A.\$\$('.menu:not([data-leaving]) .menu-item').map((one) => one.querySelector('.menu-name')?.textContent ?? one.textContent).join() === '不使用,本地语音识别,在线语音识别服务'"
ab eval "$A.menuItem('在线语音识别服务').click()" >/dev/null
expect "还没填就选网上的：直接弹出填地址、模型名、密钥的窗口（防：选上了却转不了）" "$A.sheet()?.querySelector('.sheet-title')?.textContent === '在线语音识别服务' && $G.engine === null"
check "什么都没填：「保存」「测试」都点不了；密钥框是密码框（防：存一个空的服务，密钥明文摆在窗口上）" "$A.button('保存').disabled && $A.button('测试').disabled && $A.field('key').type === 'password' && $A.field('key').placeholder === '储存在本机钥匙串中'"
ab eval "$A.button('取消').click()" >/dev/null
expect "取消：窗口收起，还是先不转（防：没填完也算选上了）" "!$A.sheet() && $engine.textContent.includes('不使用') && $G.engine === null"

# —— 再选一回，填了测试：不通的那一项标红
ab eval "$engine.click()" >/dev/null
ab eval "$A.menuItem('在线语音识别服务').click()" >/dev/null
expect "再选网上的：窗口又弹出来，框里是空的" "!!$A.sheet() && $A.field('url').value === ''"
ab eval "$A.type('url', 'api.openai.com/v1'); $A.type('model', 'whisper-1'); $A.button('测试').click()" >/dev/null
expect "地址没写 https://：接口地址那一格标红，框下面说怎么写（防：只说不通，不知道改哪一项）" "$bad === 'url' && $A.field('url').getAttribute('aria-invalid') === 'true' && $A.status().startsWith('连接失败：接口地址应以 http:// 或 https:// 开头') && $A.\$('.sheet .set-form-status').dataset.tone === 'error'"
ab eval "$A.type('url', 'https://api.openai.com/v1')" >/dev/null
check "改了：刚才的红和原因都不算了（防：改对了还标着红）" "$bad === '' && $A.status() === ''"
ab eval "$A.type('key', 'sk-wrong'); $A.button('测试').click()" >/dev/null
expect "密钥不对：密钥那一格标红（防：以为是地址错了）" "$bad === 'key' && $A.status().startsWith('连接失败：密钥无效') && JSON.stringify($G.tested.at(-1)) === JSON.stringify({ url: 'https://api.openai.com/v1', model: 'whisper-1', key: 'sk-wrong' })"
ab eval "$A.type('key', 'sk-good'); $A.button('测试').click()" >/dev/null
expect "换了密钥再测：能用、多快，哪一格都不红" "$A.status() === '连接正常 · 0.4 秒' && $A.\$('.sheet .set-form-status').dataset.tone === 'success' && $bad === ''"
ab eval "$A.button('保存').click()" >/dev/null
expect "保存：窗口收起，选上了网上的，提示条说能转了（防：存了还得再去下拉里选一回）" "!$A.sheet() && $G.engine === 'online' && $G.key === 'sk-good' && $engine.textContent.includes('在线语音识别服务') && $service === 'OpenAI · whisper-1' && $A.last() === '已保存，现在可以转写视频'"
check "密钥没回到网页上（防：密钥摆在页面里，截图、交给 AI 时漏出去）" "!document.body.innerHTML.includes('sk-good')"

# —— 「设置」再打开：是存着的；密钥留空不动；在框里按 ↩ 存
ab eval "$setup.click()" >/dev/null
expect "点「设置」：框里是存着的地址和模型名，密钥空着、写着不改就留空（防：编辑一回把密钥清掉）" "$A.field('url').value === 'https://api.openai.com/v1' && $A.field('model').value === 'whisper-1' && $A.field('key').value === '' && $A.field('key').placeholder === '已储存在钥匙串中，留空则不更改'"
ab eval "$A.type('model', 'whisper-large-v3'); $A.field('model').dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }))" >/dev/null
expect "改模型名按 ↩：存上，密钥还是原来那把，还是网上的" "!$A.sheet() && $G.model === 'whisper-large-v3' && $G.key === 'sk-good' && $G.engine === 'online' && $service === 'OpenAI · whisper-large-v3'"

# —— 什么时候转（第 04 张）：改成马上转；在窗口里改服务不动它
ab eval "$when.click()" >/dev/null
names="$A.\$\$('.menu:not([data-leaving]) .menu-item').map((one) => one.querySelector('.menu-name')?.textContent ?? one.textContent)"
expect "开始时机的下拉：手动、存好后自动开始" "$names.join() === '手动,存好后自动开始'"
ab eval "$A.menuItem('存好后自动开始').click()" >/dev/null
expect "选马上转：后台记下了，说明换成下好就转、评论里的不自动转（防：选了没存上；以为评论里的也会自动转、或者不知道会不会花钱）" \
  "$G.when === 'downloaded' && $when.textContent.includes('存好后自动开始') && $whenDesc === '视频下载或添加到资料库后自动转写，评论中的视频除外'"\
" && $G.key === 'sk-good' && $G.model === 'whisper-large-v3'"
ab eval "$setup.click()" >/dev/null
expect "再点「设置」（检查自己的准备）" "!!$A.sheet()"
ab eval "$A.button('保存').click()" >/dev/null
expect "在窗口里点保存：还是马上转（防：改一回服务，「开始时机」被改回自己点）" "!$A.sheet() && $G.when === 'downloaded' && $when.textContent.includes('存好后自动开始')"

# —— 转完整理（第 05 张）：开关，存上；没给「校对」分模型时说明里说；在窗口里改服务不动它
check "转完整理默认关着，说明写关着时只有带时间的原文" "$tidy.getAttribute('aria-checked') === 'false' && $tidyDesc === '添加标点和分段，更正识别错误，不改变原意'"
ab eval "$tidy.click()" >/dev/null
expect "打开：后台记下了；还没给整理视频文字分模型，说明说去上面功能分配选（防：开了以为会整理，其实只留原文）" \
  "$G.tidy === true && $tidy.getAttribute('aria-checked') === 'true' && $tidyDesc.startsWith('请先在「功能分配」中为「校对」选择模型') && $G.when === 'downloaded'"
ab eval "$T.row('校对').querySelector('.select').click()" >/dev/null
expect "点整理视频文字的下拉（检查自己的准备）" "!!$A.menuItem('Gemini 轻量')"
ab eval "$A.menuItem('Gemini 轻量').click()" >/dev/null
expect "给整理视频文字选了模型：说明写用它整理、在哪换（待定第 29 张；防：选好了还说要去选；看不出是哪个模型整理的）" "$A.fake().uses.tidyTranscript === 'm00000001' && $tidyDesc === '使用 Gemini 轻量，可在「功能分配」中更换'"

# —— 外文的转完翻成中文（待定第 29 张）：开关，默认关着；开着时写用哪个模型翻，没分模型说去功能分配选
check "转完翻成中文默认关着，排在转完整理下面，说明写它做什么（防：网上的模型按次收费，没开就自己翻）" \
  "$translate.getAttribute('aria-checked') === 'false' && $G.translate === false && $translateDesc === '将外文文字稿译为中文' && \
  $tidy.closest('[data-row]').nextElementSibling === $translate.closest('[data-row]')"
ab eval "$translate.click()" >/dev/null
expect "打开：后台记下了，说明写用外文翻译那个模型翻、在哪换（防：看不出是哪个模型翻的）" "$G.translate === true && $translate.getAttribute('aria-checked') === 'true' && $translateDesc === '使用 Gemini 轻量，可在「功能分配」中更换' && $G.tidy === true"
ab eval "$T.row('翻译').querySelector('.select').click()" >/dev/null
expect "点外文翻译的下拉（检查自己的准备）" "!!$A.menuItem('不使用')"
ab eval "$A.menuItem('不使用').click()" >/dev/null
expect "外文翻译不用模型了：说明说去上面功能分配选（防：开了以为会翻，其实不翻）" "!$A.fake().uses.translate && $translateDesc === '请先在「功能分配」中为「翻译」选择模型'"
ab eval "$T.row('翻译').querySelector('.select').click()" >/dev/null
expect "再点外文翻译的下拉（检查自己的准备）" "!!$A.menuItem('Gemini 轻量')"
ab eval "$A.menuItem('Gemini 轻量').click()" >/dev/null
expect "外文翻译换回 Gemini 轻量（检查自己的准备）" "$A.fake().uses.translate === 'm00000001' && $translateDesc.startsWith('使用 Gemini 轻量')"
ab eval "$setup.click()" >/dev/null
expect "再点「设置」（检查自己的准备）" "!!$A.sheet()"
ab eval "$A.button('保存').click()" >/dev/null
expect "在窗口里点保存：还开着整理、翻译（防：改一回服务，整理、翻译被关掉）" "!$A.sheet() && $G.tidy === true && $tidy.getAttribute('aria-checked') === 'true' && $G.translate === true && $translate.getAttribute('aria-checked') === 'true'"

# —— 改回先不转：填的留着
ab eval "$engine.click()" >/dev/null
ab eval "$A.menuItem('不使用').click()" >/dev/null
expect "改回先不转：后台记下了，填的地址和模型名还在（防：换回去一下，要重新填一遍）" "$G.engine === null && $G.url === 'https://api.openai.com/v1' && $engine.textContent.includes('不使用') && $service === 'OpenAI · whisper-large-v3'"
check "先不转时还选着马上转：说明说服务设好以后下好的才会转（防：以为下好了就会转，其实一个都没转）" "$whenDesc === '语音识别服务设置完成后，才会自动转写'"

# —— 本机模型（第 03 张）：本地语音识别没下好也选得上，说差什么、能去下载；下好开着才算能转；关着说去打开
check "本地语音识别那一行：写多大、识别一小时约多久，按钮「下载并使用」（防：不知道本机模型多大、多快、去哪下）" \
  "$local === '约 3.1 GB · 识别一小时的视频约需 3 分钟' && $localButton.textContent === '下载并使用'"
ab eval "$engine.click()" >/dev/null
ab eval "$A.menuItem('本地语音识别').click()" >/dev/null
expect "还没下就选本机模型：存上了，说明和提示条说本地语音识别尚未下载、带「去下载」，马上转那一行说下好打开以后才转（防：选上了以为能转，下好的视频一个都没转）" "$G.engine === 'local' && $engine.textContent.includes('本地语音识别') && $engineDesc.startsWith('本地语音识别尚未下载') && $A.last().startsWith('本地语音识别尚未下载') && [...document.querySelectorAll('.toast:not([data-leaving]) button')].some((b) => b.textContent === '前往下载') && $whenDesc === '本地语音识别下载并开启后，才会自动转写'"
ab eval "Object.assign($asr, { state: 'downloading', progress: 40, bytes: 1240000000 })" >/dev/null
reopen
expect "在下：本地语音识别那一行写下到几成" "$local === '已下载 40%' && $localButton.textContent === '管理'"
ab eval "Object.assign($asr, { state: 'failed', progress: 12, error: '无法连接网络' })" >/dev/null
reopen
expect "没下成：写停在哪、为什么，按钮「继续下载」" "$local === '下载失败（12%）：无法连接网络' && $localButton.textContent === '继续下载'"
ab eval "Object.assign($asr, { state: 'ready', progress: 100, on: true, bytes: 3100000000 })" >/dev/null
reopen
expect "下好了、开着：能转了，说在这台 Mac 上转、声音不传到网上（防：下好了还说没下）" \
  "$engineDesc === '在详情的「视频文字」中点「转写」' && $local === '已开启，音频不会上传' && $whenDesc.startsWith('视频下载或添加到资料库后自动转写')"
ab eval "$asr.on = false" >/dev/null
reopen
expect "在「模型」里关掉了：说它关着，按钮「管理」（防：关着还以为能转）" \
  "$engineDesc === '本地语音识别未开启，请在设置的「模型」中开启' && $local === '已下载，未开启' && $localButton.textContent === '管理'"
ab eval "$localButton.click()" >/dev/null
expect "点「管理」：到设置「模型」，本地语音识别那一行在（防：说去打开，却不知道在哪）" "$T.title() === '模型' && !!$T.\$('.settings [data-model=asr]')"
ab eval "Object.assign($asr, { state: 'none', progress: 0, on: false, bytes: 0 }); $T.tab('AI 功能').click()" >/dev/null
expect "回到「AI 功能」（检查自己的准备）" "!!$engine"
ab eval "$engine.click()" >/dev/null
ab eval "$A.menuItem('不使用').click()" >/dev/null
expect "改回先不转（检查自己的准备）" "$G.engine === null && $engine.textContent.includes('不使用') && $localButton.textContent === '下载并使用'"
# 下载只走一步就停着：一直下的话，还没看它就下好了
ab eval "$pace.hold('localModel'); $localButton.click(); $pace.step('localModel')" >/dev/null
expect "点「下载并使用」：选上本机模型、叫后台下本地语音识别，提示条说下好就用它转，这一行写下到几成（防：选和下要分两处点，下好了还得再回来选）" \
  "$G.engine === 'local' && \
  $T.sent('request').filter((m) => m.path === '/v1/local/model' && JSON.parse(m.body).key === 'asr' && \
  JSON.parse(m.body).action === 'download').length === 1 && \
  $A.last() === '正在下载本地语音识别（3.1 GB），完成后自动使用' && $local.startsWith('已下载 ')"
ab eval "$asr.progress = 92; $pace.release('localModel')" >/dev/null
expect "下完了：不用刷新，用什么转那一行变成能转了，本机模型写已下好（防：下好了还说没下好）" \
  "$engineDesc === '在详情的「视频文字」中点「转写」' && $local === '已开启，音频不会上传' && $asr.state === 'ready'"
ab eval "Object.assign($asr, { state: 'none', progress: 0, on: false, running: false, bytes: 0 })" >/dev/null
reopen
expect "（检查自己的准备）本地语音识别回到没下" "$localButton?.textContent === '下载并使用'"
ab eval "$engine.click()" >/dev/null
ab eval "$A.menuItem('不使用').click()" >/dev/null
expect "改回先不转（检查自己的准备）" "$G.engine === null && $engine.textContent.includes('不使用')"

# —— YouTube 工具（YouTube这条线第 08 张）：「视频转写」最后一行。没下过写多大、用在哪；点「下载」写下到几成，下好写两样的版本、
# 什么时候看过新版，提示条说已下载；「检查更新」没新版说已是最新，有新版换上、说已更新，没成说原因、旧的照样能用；在下、在看新版时按不了
tools="($T.\$('.settings [data-row=\"YouTube 工具\"] .set-desc')?.textContent ?? '')"
toolsButton="$T.\$('.settings [data-row=\"YouTube 工具\"] .button')"
YT=window.__fakeShell.video.youtubeTools
expect "最后一行是「YouTube 工具」：没下过写多大、用在哪，按钮「下载」（防：不知道转 YouTube 要它、多大）" \
  "$tools === '未下载 · 约 80 MB · 用于转写无字幕的 YouTube 视频' && $toolsButton?.textContent === '下载' \
   && [...$group.querySelectorAll('.set-row')].at(-1)?.dataset.row === 'YouTube 工具'"
# 停在下到 70% 那一截：开头一步、35% 一步先放过去
stop_at_70="$pace.hold('youtubeTools'); $pace.step('youtubeTools'); $pace.step('youtubeTools')"
ab eval "$stop_at_70; $toolsButton.click()" >/dev/null
expect "点「下载」：叫后台下，这一行写下到几成，按钮按不了（防：点了没反应，又连点几回）" \
  "JSON.stringify($YT.asked) === '[\"download\"]' && $tools === '正在下载 70%' && $toolsButton.disabled"
ab eval "$pace.release('youtubeTools')" >/dev/null
expect "下好了：写两样的版本、刚刚看过新版，提示条说已下载，按钮换成「检查更新」" \
  "$tools === 'yt-dlp 2026.12.12 · Deno 2.9.9 · 刚刚已检查更新' && $A.last() === 'YouTube 工具已下载' \
   && $toolsButton.textContent === '检查更新' && !$toolsButton.disabled"
ab eval "$toolsButton.click()" >/dev/null
expect "点「检查更新」、没有新版：提示条说已是最新，版本不变（防：没新版也不说一声，像没点上）" \
  "$A.last() === 'YouTube 工具已是最新版本' && $tools.startsWith('yt-dlp 2026.12.12 · Deno 2.9.9 · ')"
ab eval "$stop_at_70; $YT.newer = { ytdlp: '2026.12.20', deno: '2.9.9' }; $toolsButton.click()" >/dev/null
expect "有新版：换的时候写更新到几成、按不了" "$tools === '正在更新 70%' && $toolsButton.disabled"
ab eval "$pace.release('youtubeTools')" >/dev/null
expect "换好了：写新的版本，提示条说已更新到最新版本" "$tools.startsWith('yt-dlp 2026.12.20 · Deno 2.9.9 · ') && $A.last() === 'YouTube 工具已更新到最新版本'"
ab eval "$YT.failure = '无法连接 GitHub'; $toolsButton.click()" >/dev/null
expect "检查更新没成：提示条说原因，这一行写更新失败、悬停说明是原因，旧的照样写着（防：没成就说下载失败、以为转不了）" \
  "$A.last() === '检查更新失败：无法连接 GitHub' && $tools === 'yt-dlp 2026.12.20 · Deno 2.9.9 · 更新失败，下次使用时重试' \
   && $T.\$('.settings [data-row=\"YouTube 工具\"] .set-desc span')?.title === '无法连接 GitHub'"
ab eval "$YT.failure = null" >/dev/null

# —— 后台没开：都点不了
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：用什么转、开始时机、转完整理、转完翻译、设置、YouTube 工具 都点不了" \
  "$engine.disabled && $when.disabled && $tidy.disabled && $translate.disabled && $setup.disabled && $toolsButton.disabled"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台回来：又能点了" "!$engine.disabled && !$when.disabled && !$setup.disabled"
no_page_errors "设置「视频转写」"
