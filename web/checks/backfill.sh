# 网页检查：设置「收集」里「下载状态」那一组的补下载、删掉已下载的（媒体下载第 02 张；browserCheck.sh 拼进来跑，接在 mediaDownload.sh 后面，用 settingsPage.sh 的 $T）。
# 看：不在补时一行写几张未下载＋「立即下载」，都下了写「已全部下载」、左边绿勾，关着下载不显示；打开总开关时问补不补（蓝的选择框：几张、多大、多久排成要点，一句为什么慢），
# 以后再说什么都不动，开始下载就开始；那一行左边是进度圈，能暂停、继续，在等写多久后继续，补完写「已全部下载」；
# 关掉时问已经下好的删不删（红的，焦点在「保留」、↩ 是保留），保留什么都不动，删除右下角说释放多少；
# 有单独下载的多一个「同时删除单独下载的 N 个」，默认不勾、留着，勾上按钮换字、一起删；只剩单独下载的不问（下载与导出第 05 张）。
# 假后台在 fakeBackfill.ts，接着 mediaDownload.sh 的样子：开着、只勾 X。每个 ✓ 后面写着它防什么问题。
B="$T.settings().backfill"
bf_row="$T.row('补下载')"
bf_label="$bf_row?.querySelector('.set-label')?.textContent"
bf_desc="$bf_row?.querySelector('.set-desc')?.textContent"
bf_button="$bf_row?.querySelector('.set-end button')"
switch="$T.row('下载媒体').querySelector('[role=switch]')"
dialog="document.querySelector('.confirm-backdrop:not([data-leaving]) .confirm')"
no_dialog="!document.querySelector('.confirm-backdrop')"
# 最近一回问的是哪几样：「图片的来源|视频的来源」
last_asked="[$B.asked.at(-1).images.join(), $B.asked.at(-1).videos.join()].join('|')"
asked="((path) => $B.asked.filter((a) => a.path === path).length)"
answer="((which) => $dialog.querySelector('[data-answer=\"' + which + '\"]').click())"
reopen="$T.tab('关于').click(); setTimeout(() => $T.tab('收集').click(), 50)"

ab eval "$B.local = { bytes: 1500000000, files: 4800 }" >/dev/null
expect "都下了：「下载状态」里一行是「图片和视频」、下面写「已全部下载」，左边绿勾，没有按钮" \
  "$bf_label === '图片和视频' && $bf_desc === '已全部下载' && $bf_row.querySelector('.status-mark')?.dataset.state === 'done' && !$bf_button"
ab eval "$B.missing = { images: 3230, videos: 0, bytes: 969000000, seconds: 11690 }; $reopen" >/dev/null
expect "还有没下的：写几张、约多大、慢速约多久，带「立即下载」，左边灰点（防：不知道还有多少只是原地址）" "$bf_label === '3,230 张图片未下载' && $bf_desc === '约 969 MB，慢速下载预计需约 3 小时' && $bf_button?.textContent === '立即下载' && $bf_row.querySelector('.status-mark')?.dataset.state === 'idle'"

ab eval "$switch.click()" >/dev/null
expect "关掉下载：问删不删已下载的，红的，要点写几个文件、能释放多少，一句写明后果，按钮「保留」「删除并释放 1.5 GB」" "$dialog?.dataset.tone === 'danger' && $dialog.querySelector('.confirm-title').textContent === '删除 X 已下载的图片和视频？' && $dialog.querySelector('.facts').textContent === '文件4,800 个可释放1.5 GB' && $dialog.querySelector('.confirm-detail').textContent.includes('原网站已删除的内容将无法显示') && $dialog.querySelector('.confirm-detail').textContent.includes('备份中的旧版本') && $dialog.querySelector('[data-answer=yes]').textContent === '删除并释放 1.5 GB' && $dialog.querySelector('[data-answer=no]').textContent === '保留'"
check "焦点在「保留」上（防：顺手按 ↩ 把下好的全删了）" "document.activeElement?.dataset.answer === 'no'"
check "没有单独下载的：不出「同时删除单独下载的」那个勾（防：出一个「0 个」的勾）" "!$dialog.querySelector('.confirm-check')"
ab press Enter >/dev/null
expect "按 ↩ 是保留：什么都不删，关着下载、没在补，那一行不显示" "$no_dialog && $asked('/v1/downloads/local/remove') === 0 && $B.local.files === 4800 && $T.settings().mediaDownload.enabled === false && !$bf_row"

ab eval "$switch.click()" >/dev/null
expect "再打开：问以前未保存的下不下，蓝的选择框，要点写几张、多大、多久，一句为什么慢（不写隔几秒），按钮「以后再说」「开始下载」，焦点在「开始下载」上" "$dialog?.dataset.tone === 'choice' && $dialog.querySelector('.confirm-title').textContent === '下载 X 以前未保存的图片和视频？' && $dialog.querySelector('.facts').textContent === '图片3,230 张大小约 969 MB预计用时约 3 小时' && $dialog.querySelector('.confirm-detail').textContent.includes('避免被网站限制') && !$dialog.textContent.includes('1～3 秒') && $dialog.querySelector('[data-answer=no]').textContent === '以后再说' && document.activeElement?.textContent === '开始下载'"
ab eval "$answer('no')" >/dev/null
expect "以后再说：不开始，那一行照旧写几张未下载" "$no_dialog && $asked('/v1/downloads/backfill/start') === 0 && $bf_label === '3,230 张图片未下载'"

ab eval "$bf_button.click()" >/dev/null
expect "点「立即下载」：按慢速补这几个来源，那一行左边是进度圈、写着为什么慢，按钮换成「暂停」" "$asked('/v1/downloads/backfill/start') === 1 && $last_asked === 'x|x' && $bf_label?.startsWith('正在下载 · ') && $bf_label.endsWith(' / 3,230') && !!$bf_row.querySelector('.status-mark[data-state=progress][role=progressbar]') && $bf_desc.includes('1～3 秒') && $bf_button?.textContent === '暂停'"
ab eval "$bf_button.click()" >/dev/null
expect "暂停：停在那里，写已暂停、还要多久，左边黄点，按钮「继续」" "$B.phase === 'paused' && $bf_label?.startsWith('已暂停 · ') && /^还需约 \\d+ (分钟|小时)，继续后将从暂停处下载$/.test($bf_desc) && $bf_row.querySelector('.status-mark')?.dataset.state === 'attention' && $bf_button?.textContent === '继续'"
ab eval "$bf_button.click()" >/dev/null
expect "继续：接着下" "$B.phase === 'running' && $bf_button?.textContent === '暂停'"
ab eval "$B.phase = 'resting'; $B.restUntil = new Date(Date.now() + 12 * 60000).toISOString()" >/dev/null
expect "在等：隔一会儿问一次补到哪了，写多久后继续（防：以为卡住了）" "$bf_desc?.startsWith('约 12 分钟后继续')"
ab eval "$B.phase = 'running'; $B.restUntil = null; $B.perStep = 100000" >/dev/null
expect "补完：那一行写「已全部下载」，不再一直问" "($bf_desc === '已全部下载' && $B.phase === 'idle') || $bf_desc + ' ' + JSON.stringify($B)"

ab eval "$B.perStep = 1; $switch.click()" >/dev/null
expect "再关掉：又问删不删" "$dialog?.dataset.tone === 'danger'"
ab eval "$answer('yes')" >/dev/null
expect "删除：后台删的是去掉的那个来源，右下角说释放多少（防：删了看不出腾出来没有）" "$no_dialog && $asked('/v1/downloads/local/remove') === 1 && $last_asked === 'x|x' \
  && [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('已删除，释放 1.5 GB'))"
ab eval "$switch.click()" >/dev/null
expect "又打开：没有要补的就不问，直接开着" "$no_dialog && $T.settings().mediaDownload.enabled === true"

# 图片、视频分开勾（待定第 59 张）：只去掉、只勾上视频时，问的、删的、下的都只是视频
video_tick="$T.\$('.settings [data-source=x] [data-kind-of=videos]')"
ab eval "$B.local = { bytes: 308000000, files: 12 }; $video_tick.click()" >/dev/null
expect "只去掉视频：问的是删不删视频，不提图片（防：想腾地方删视频，图片也跟着没了）" "$dialog?.querySelector('.confirm-title').textContent === '删除 X 已下载的视频？'"
ab eval "$answer('yes')" >/dev/null
expect "删除：后台只删视频" "$no_dialog && $asked('/v1/downloads/local/remove') === 2 && $last_asked === '|x'"
ab eval "$B.missing = { images: 0, videos: 12, bytes: 308000000, seconds: 40 }; $video_tick.click()" >/dev/null
expect "只勾上视频：问的是补不补视频" "$dialog?.querySelector('.confirm-title').textContent === '下载 X 以前未保存的视频？' && $dialog.querySelector('.facts').textContent.startsWith('视频12 个')"
ab eval "$B.perStep = 100000; $answer('yes')" >/dev/null
expect "开始下载：后台只下视频，图片不碰" "$no_dialog && $B.asked.at(-1).path === '/v1/downloads/backfill/start' && $last_asked === '|x'"
expect "补完" "$B.phase === 'idle' && $bf_desc === '已全部下载'"

# 单独下载的（下载与导出第 05 张）：自己点「下载」存的，关掉下载时默认留着，勾上才一起删
check_row="$dialog?.querySelector('.confirm-check [role=checkbox]')"
yes_text="$dialog?.querySelector('[data-answer=yes]')?.textContent"
ab eval "$B.perStep = 1; $B.local = { bytes: 1500000000, files: 4800, singles: { bytes: 300000000, files: 6 } }; $switch.click()" >/dev/null
expect "有单独下载的：按钮上面多一个「同时删除单独下载的 6 个（300 MB）」，默认不勾，按钮照旧只算自动下好的（防：关掉下载连自己存的也一起没了）" \
  "$check_row?.textContent === '同时删除单独下载的 6 个（300 MB）' && $check_row.getAttribute('aria-checked') === 'false' && $yes_text === '删除并释放 1.5 GB'"
check "焦点照旧在「保留」上" "document.activeElement?.dataset.answer === 'no'"
ab press Shift+Tab >/dev/null
check "Shift+Tab 走到勾上（防：键盘勾不着）" "document.activeElement === $check_row"
ab press Space >/dev/null
expect "空格勾上：按钮上的字连单独下载的算上（防：勾了以后不知道一共删多少）" "$check_row.getAttribute('aria-checked') === 'true' && $yes_text === '删除并释放 1.8 GB'"
ab press Space >/dev/null
expect "再按空格去掉：按钮换回来" "$check_row.getAttribute('aria-checked') === 'false' && $yes_text === '删除并释放 1.5 GB'"
ab press Tab >/dev/null; ab press Tab >/dev/null
check "Tab 轮着走：勾 → 保留 → 删除（防：Tab 只在两个按钮间换，勾够不着）" "document.activeElement?.dataset.answer === 'yes'"
ab eval "window.__removes = $asked('/v1/downloads/local/remove'); $answer('yes')" >/dev/null
expect "不勾就删：后台只删自动下好的，单独下载的留着，右下角说释放 1.5 GB（防：不勾也一起删了）" \
  "$no_dialog && $asked('/v1/downloads/local/remove') === window.__removes + 1 && $B.asked.at(-1).singles === undefined && $B.local.singles?.files === 6 \
  && [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('已删除，释放 1.5 GB'))"
ab eval "$switch.click()" >/dev/null
expect "又打开（检查自己的准备）" "$no_dialog && $T.settings().mediaDownload.enabled === true"
ab eval "$switch.click()" >/dev/null
expect "只剩单独下载的：关掉时不问，单独下载的留着（防：弹一个「文件 0 个」的问话）" \
  "$no_dialog && $T.settings().mediaDownload.enabled === false && $asked('/v1/downloads/local/remove') === window.__removes + 1"
ab eval "$switch.click()" >/dev/null
expect "又打开（检查自己的准备）" "$no_dialog && $T.settings().mediaDownload.enabled === true"
ab eval "$B.local = { bytes: 1500000000, files: 4800, singles: { bytes: 300000000, files: 6 } }; $switch.click()" >/dev/null
expect "再关掉：又问，勾照旧不勾（防：上回的勾带过来）" "$check_row?.getAttribute('aria-checked') === 'false'"
ab eval "$check_row.click()" >/dev/null
expect "点一下勾上" "$check_row.getAttribute('aria-checked') === 'true' && $yes_text === '删除并释放 1.8 GB'"
ab eval "$answer('yes')" >/dev/null
expect "勾上再删：叫后台连单独下载的一起删，右下角说释放 1.8 GB" \
  "$no_dialog && $B.asked.at(-1).singles === true && !$B.local.singles \
  && [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('已删除，释放 1.8 GB'))"
ab eval "$switch.click()" >/dev/null
expect "打开下载放回原样（检查自己的准备：后面的检查照开着看）" "$no_dialog && $T.settings().mediaDownload.enabled === true"
ab eval "$B.local = { bytes: 0, files: 0 }" >/dev/null
# 要补的里面有哔哩哔哩的视频、下载工具还没下过（哔哩哔哩这条线第 06 张）：先问一句，取消不开始，答应了带上 tools
bili_tick="$T.\$('.settings [data-source=bili] [data-kind-of=videos]')"
ab eval "$B.missing = { images: 0, videos: 3, bytes: 300000000, seconds: 9 }; $B.askTools = true; $reopen" >/dev/null
expect "有三个视频没下（检查自己的准备）" "$bf_label === '3 个视频未下载' && !!$bili_tick"
ab eval "$bili_tick.click()" >/dev/null
expect "勾上哔哩哔哩的视频：先问补不补（检查自己的准备）" "$dialog?.querySelector('[data-answer=yes]')?.textContent === '开始下载'"
ab eval "$answer('yes')" >/dev/null
tools_title="$dialog?.querySelector('.confirm-title')?.textContent"
expect "答应补，工具没下过：再问要不要先下工具（防：排上几个全没下成，才知道缺工具）" "$tools_title === '先下载视频下载工具？'"
ab eval "window.__starts = $asked('/v1/downloads/backfill/start'); $answer('no')" >/dev/null
expect "取消：不开始补，也不当出错（防：取消了还弹「补下载未开始」）" \
  "$no_dialog && $asked('/v1/downloads/backfill/start') === window.__starts && $B.phase === 'idle' \
  && ![...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('补下载未开始'))"
ab eval "$bf_button.click()" >/dev/null
expect "点「立即下载」也问" "$tools_title === '先下载视频下载工具？'"
ab eval "$B.perStep = 0; $answer('yes')" >/dev/null  # 停在开始那一下：一共才三个，看得慢一点就已经补完了
expect "答应了：带上 tools 开始补（防：问完就没下文）" \
  "$no_dialog && $B.asked.filter((one) => one.path === '/v1/downloads/backfill/start').at(-1).tools === true && $bf_label?.startsWith('正在下载 · ')"
ab eval "$B.perStep = 100000; $bili_tick.click()" >/dev/null
expect "补完、去掉哔哩哔哩的勾（检查自己的准备：后面的检查照只勾 X 看）" "$bf_desc === '已全部下载' && $T.settings().mediaDownload.videos.join() === 'x'"
no_page_errors "补下载"
