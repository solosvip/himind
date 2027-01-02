# 网页检查：设置「模型」里的本地模型（搜索第 04 张；browserCheck.sh 拼进来跑，用 lib/settingsPage.zsh 的 open_settings_page 开页、它装的 $T）。
# 看：平时（不加 ?sources=all）「模型」页最下面有「本地模型」一组，三行：语义搜索、本地语音识别、识别图片文字（视频转文字第 03 张，几样多大对得上）；下载前先问、下的时候写在下哪一样、
# 暂停接着；没下成写停在哪、为什么，「重试」接着下；下好了开着，写模型在不在内存里；关掉时问删不删（焦点在「保留模型」，↩ 是保留），
# 保留只是关掉、再打开不用重下；删掉右下角说腾出多少，又回到「下载」；下到一半的在「了解更多」里能删，删前问一句；后台没开点不了。
# 假后台在 fakeLocal.ts。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_settings_page
enter_settings '模型'
L=window.__fakeShell.local
M="$T.\$('.settings [data-model=semantic]')"
# 说明那一句（后面的「了解更多」按钮不算）
desc="($M?.querySelector('.set-desc')?.firstChild?.textContent ?? '')"
ends="[...($M?.querySelectorAll('.set-end button') ?? [])].map((b) => b.textContent).join()"
press="((label) => [...$M.querySelectorAll('.set-end button')].find((b) => b.textContent === label).click())"
toggle="$M?.querySelector('[role=switch]')"
sheet_button="((label) => [...document.querySelectorAll('.sheet button')].find((b) => b.textContent === label))"
dialog="document.querySelector('.confirm-backdrop:not([data-leaving]) .confirm')"
no_dialog="!document.querySelector('.confirm-backdrop')"
answer="((which) => $dialog.querySelector('[data-answer=\"' + which + '\"]').click())"
toast="((text) => [...document.querySelectorAll('.toast:not([data-leaving])')].some((t) => t.textContent.includes(text)))"
asked="((action) => $T.sent('request').filter((m) => m.path === '/v1/local/model' && JSON.parse(m.body).action === action).length)"

expect "「本地模型」一组三行（防：后台接上了语义搜索，设置里却找不到）：语义搜索「下载 5.4 GB」、本地语音识别「下载 3.1 GB」、识别图片文字「下载 0.3 GB」" "$T.title() === '模型' \
  && $T.\$\$('.settings [data-group=\"本地模型\"] [data-model]').map((one) => one.dataset.model).join() === 'semantic,asr,pictures' \
  && $M?.dataset.state === 'none' \
  && $ends === '下载 5.4 GB' && [...$T.\$('.settings [data-model=asr] .set-end').querySelectorAll('button')].map((b) => b.textContent).join() === '下载 3.1 GB' \
  && [...$T.\$('.settings [data-model=pictures] .set-end').querySelectorAll('button')].map((b) => b.textContent).join() === '下载 0.3 GB'"
ab eval "$T.\$('.settings [data-model=asr] .set-more').click()" >/dev/null
expect "本地语音识别的「了解更多」：要下的几样（运行环境和语义搜索共用、MLX 和库、Qwen3-ASR 1.7B）加起来对得上「需下载 3.1 GB」，写转写时约占 4.5 GB 内存（照后台给的数；防：还写着旧的 1.5 GB、转完删视频）" "!!$sheet_button('下载并开启') && $T.\$('.sheet .about-stat dd').textContent === '3.1 GB' && ['与语义搜索共用', '0.1 GB', 'MLX 和语音识别所需的库', '0.5 GB', 'Qwen3-ASR 1.7B 模型', '2.5 GB', '约占 4.5 GB'].every((one) => $T.\$('.sheet').textContent.includes(one)) && !$T.\$('.sheet').textContent.includes('1.5 GB')"
ab eval "$sheet_button('以后再说').click()" >/dev/null
expect "关上（检查自己的准备）" "!$T.\$('.sheet')"
ab eval "$M.querySelector('.set-more').click()" >/dev/null
expect "「了解更多」：写从魔搭和国内镜像下、放在资料库、平时不占内存（防：不知道下到哪、开着会不会一直吃内存）" "!!$T.\$('.sheet') && $T.\$('.sheet').textContent.includes('魔搭') && $T.\$('.sheet').textContent.includes('国内的 PyPI 镜像') && $T.\$('.sheet').textContent.includes('资料库') && $T.\$('.sheet').textContent.includes('闲置 10 分钟后释放')"
check "方向二（待定第 35 张）：一句话说能做什么、四格要点不放图标、三个数字，标题前面没有图标，详细信息先收着" "$T.\$('.sheet .about-lead').textContent === '用一句话描述，即可找到收藏过的内容。' && $T.\$\$('.sheet .about-feat').length === 4 && !$T.\$('.sheet .about-feats .icon') && !$T.\$('.sheet-head .icon') && $T.\$\$('.sheet .about-stat').length === 3 && !$T.\$('.sheet details').open && !$T.\$('.sheet .disclosure-body .facts').checkVisibility()"
ab eval "$T.\$('.sheet summary').click()" >/dev/null
expect "点「详细信息」：展开，列出要下的几样各多大" "$T.\$('.sheet details').open && $T.\$('.sheet .disclosure-body .facts').checkVisibility()"
check "窗口里要下的几样加起来对得上「需下载 5.4 GB」（防：说一共 5.6 GB、上面写 5.4 GB）" "!!$sheet_button('下载并开启') && $T.\$('.sheet .about-stat dd').textContent === '5.4 GB' && $T.\$('.sheet').textContent.includes('0.1 GB') && $T.\$('.sheet').textContent.includes('1.0 GB') && $T.\$('.sheet').textContent.includes('4.3 GB')"
# 下载自己一步步往下走：停住，看过了再放它走（假后台的 pace.ts），不赶在它下完以前看
ab eval "$pace.hold('localModel'); $sheet_button('下载并开启').click(); $pace.step('localModel')" >/dev/null
expect "点了才开始下：后台收到下载，左边是进度圈、右边「暂停」，说明写正在下哪一样" "$asked('download') === 1 && $M?.dataset.state === 'downloading' && $ends === '暂停' && !!$M.querySelector('.status-mark[data-state=progress][role=progressbar]') && $desc.startsWith('正在下载')"
expect "在下时说明写这一步自己下了多少、约多大、每秒多少、剩余多久（待定第 25 张；防：装 Python 那步网慢时一直写「1%」，看着像卡死）" "/^正在下载 .+ · [\\d.]+ (KB|MB|GB) \\/ 约 [\\d.]+ (MB|GB) · 20 MB\\/秒 · 剩余(约 \\d+ 分钟|不到 1 分钟)$/.test($desc)"
ab eval "$L.speed = null; true" >/dev/null
expect "还量不出速度时只写下了多少（不写「每秒 0」吓人）" "/^正在下载 .+ · [\\d.]+ (KB|MB|GB) \\/ 约 [\\d.]+ (MB|GB)$/.test($desc)"
ab eval "$L.speed = 20000000; true" >/dev/null
ab eval "$press('暂停')" >/dev/null
expect "暂停：说明写停在多少，按钮「继续」" "$M?.dataset.state === 'paused' && $desc.startsWith('下载已暂停') && $ends === '继续'"
ab eval "$L.failAt = $L.models.semantic.progress + 8; $press('继续'); $pace.release('localModel')" >/dev/null
expect "接着下到半路没下成：写停在哪、为什么，按钮「重试」（防：没下成还像在下、看不出为什么）" "$M?.dataset.state === 'failed' && /^下载失败 · \\d+%：未能安装 Python（已尝试全部 2 个下载源）：无法连接网络$/.test($desc) && $ends === '重试'"
ab eval "$pace.hold('localModel'); $press('重试')" >/dev/null
expect "点「重试」：从停下的地方接着下" "$asked('resume') === 2 && $M?.dataset.state === 'downloading' && $ends === '暂停'"
ab eval "$pace.release('localModel')" >/dev/null
expect "下完了：右边是开关、开着，写模型在内存里（防：下好了还要再找地方打开）" "$M?.dataset.state === 'ready' && $toggle?.getAttribute('aria-checked') === 'true' && $desc.includes('正在占用内存')"

ab eval "$toggle.click()" >/dev/null
expect "关掉：问删不删，要点写模型多大，一句写明保留再开不用重下、删了语义索引一并删除，按钮「保留模型」「删除并释放 5.4 GB」" "$dialog?.querySelector('.confirm-title').textContent === '关闭语义搜索？' && $dialog.querySelector('.facts').textContent === '模型大小5.4 GB' && $dialog.querySelector('.confirm-detail').textContent.includes('无需重新下载') && $dialog.querySelector('.confirm-detail').textContent.includes('语义索引一并删除') && $dialog.querySelector('[data-answer=yes]').textContent === '删除并释放 5.4 GB' && $dialog.querySelector('[data-answer=no]').textContent === '保留模型'"
check "焦点在「保留模型」上（防：顺手按 ↩ 把 5 个 GB 删了）" "document.activeElement?.dataset.answer === 'no'"
ab press Enter >/dev/null
expect "按 ↩ 是保留：只关掉、不删，右下角说已关闭" "$no_dialog && $asked('off') === 1 && $asked('delete') === 0 && $M?.dataset.state === 'ready' && $toggle?.getAttribute('aria-checked') === 'false' && $toast('语义搜索已关闭')"
ab eval "$toggle.click()" >/dev/null
expect "再打开：不问、不重下，写歇着不占内存（关掉时模型已经卸掉了）" "$no_dialog && $asked('on') === 1 && $asked('download') === 1 && $toggle?.getAttribute('aria-checked') === 'true' && $desc.includes('未占用内存') && $toast('语义搜索已开启')"
ab eval "$toggle.click()" >/dev/null
expect "再关掉，又问" "!!$dialog"
ab eval "$answer('yes')" >/dev/null
expect "选「删掉」：删了模型，右下角说腾出多少，又回到「下载 5.4 GB」（防：删了看不出腾出来没有）" "$no_dialog && $asked('delete') === 1 && $M?.dataset.state === 'none' && $ends === '下载 5.4 GB' && $toast('已删除语义搜索的模型，释放 5.4 GB')"

ab eval "$M.querySelector('.set-end button').click()" >/dev/null
expect "再下一回" "!!$sheet_button('下载并开启')"
ab eval "$pace.hold('localModel'); $sheet_button('下载并开启').click(); $pace.step('localModel')" >/dev/null
expect "在下" "$M?.dataset.state === 'downloading' && $L.models.semantic.progress > 0"
ab eval "$press('暂停')" >/dev/null
expect "停在半路" "$M?.dataset.state === 'paused'"
ab eval "$pace.release('localModel')" >/dev/null
check "停在半路：说明后面有「了解更多」（防：下到一半不想要了，没处删）" "$desc.startsWith('下载已暂停') && !!$M.querySelector('.set-more')"
ab eval "window.__half = $L.models.semantic.bytes; $M.querySelector('.set-more').click()" >/dev/null
expect "「了解更多」里能删掉下到一半的，没有「下载」" "!!$sheet_button('删除未下载完的部分') && !$sheet_button('下载并开启')"
ab eval "$sheet_button('删除未下载完的部分').click()" >/dev/null
expect "点了先问一句（再要得重下），红的、写腾出多少" "$dialog?.dataset.tone === 'danger' && $dialog.querySelector('.confirm-title').textContent === '删除语义搜索未下载完的部分？' && $dialog.querySelector('.facts').textContent.includes('重新下载')"
ab eval "$answer('no')" >/dev/null
expect "选不删：什么都不动，照旧停着" "$no_dialog && $asked('delete') === 1 && $M?.dataset.state === 'paused'"
ab eval "$M.querySelector('.set-more').click()" >/dev/null
expect "再打开「了解更多」" "!!$sheet_button('删除未下载完的部分')"
ab eval "$sheet_button('删除未下载完的部分').click()" >/dev/null
expect "再点删" "!!$dialog"
ab eval "$answer('yes')" >/dev/null
expect "删掉：回到「下载 5.4 GB」，右下角说腾出多少" "$no_dialog && $asked('delete') === 2 && $M?.dataset.state === 'none' && $ends === '下载 5.4 GB' && $toast('已删除语义搜索的模型，释放 ')"
ab eval "Object.assign($L.models.semantic, { state: 'failed', progress: 2, error: '无法连接网络' }); $T.tab('资料库').click(); $T.tab('模型').click()" >/dev/null
expect "没下成的说明后面也有「了解更多」" "$M?.dataset.state === 'failed' && !!$M.querySelector('.set-more')"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
expect "后台没开：「重试」点不了" "[...$M.querySelectorAll('.set-end button')].every((b) => b.disabled)"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台回来：又能点了" "[...$M.querySelectorAll('.set-end button')].every((b) => !b.disabled)"
ab eval "Object.assign($L.models.semantic, { state: 'downloading', progress: 12, error: null, updating: true }); $T.tab('资料库').click(); \
  $T.tab('模型').click()" >/dev/null
expect "升级以后补装库（本地模型统一管理第 02 张）：写正在更新库、模型不用重下，右边照样能暂停" "$M?.dataset.state === 'downloading' && $desc === '正在更新组件 · 无需重新下载模型' && $ends === '暂停'"
no_page_errors "设置「模型」里的本地模型"
