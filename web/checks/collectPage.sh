# 网页检查：设置「收集」（browserCheck.sh 拼进来跑，界面整理第 07 张）。自己开页，用 $T。
# 看：「从哪里存进来」五行各写连没连上、点进去是它自己那一页、「‹ 收集」回来；插件连上、断开、是哪一版；
# 「来源」总表里打开就存那一列、收件箱里的推文；没下成的图片和重试；图片清晰度的滑块跟手、松手和键盘才存、存不上退回去；Tab 的顺序。
# 下载图片、下载视频那两列在 mediaDownload.sh，网页圆钮在 webDotSettings.sh，iPhone 和 Telegram 各自那一页在 phone.sh，GitHub 星标那一页在 githubStars.sh。每个 ✓ 后面写着它防什么问题。
move_to() { local xy; xy=$(ab eval "$1"); xy=${xy//\"/}; ab mouse move ${=xy} >/dev/null; }
ab set viewport 1440 900 >/dev/null
open_settings_page
enter_settings 收集

# —— 从哪里存进来
in_row() { print -r -- "$T.row('$1')"; }
in_desc() { print -r -- "$T.row('$1')?.querySelector('.set-desc')?.textContent"; }
in_button() { print -r -- "$T.row('$1')?.querySelector('.set-end button')"; }
expect "三组从上到下：从哪里存进来、来源、图片（防：找一个网站怎么存、下不下图要跑好几页）" \
  "$T.title() === '收集' && JSON.stringify($T.\$\$('.settings > .set-group').map((g) => g.dataset.group).filter((g) => g !== '下载状态'))
    === JSON.stringify(['从哪里存进来', '来源', '图片'])"
expect "插件连着：左边绿勾、写已连接和上次存是什么时候，右边「管理」（防：要点进去才知道连没连上）" \
  "$(in_row 浏览器插件)?.dataset.state === 'on' && $(in_row 浏览器插件).querySelector('.status-mark')?.dataset.state === 'done' && \
  $(in_desc 浏览器插件)?.startsWith('已连接 · ') && $(in_button 浏览器插件)?.textContent === '管理'"
expect "iPhone、Telegram、GitHub 星标还没设：左边灰点、写现在怎样，右边「设置」，读屏念得出设的是哪一个" \
  "['iPhone', 'Telegram', 'GitHub 星标'].every((name) => $T.row(name)?.dataset.state === 'off' \
  && $T.row(name).querySelector('.status-mark')?.dataset.state === 'idle') && \
  $(in_desc iPhone)?.startsWith('已关闭') && $(in_desc Telegram) === '未设置' && $(in_desc 'GitHub 星标') === '未设置' && \
  $(in_button iPhone)?.textContent === '设置' && $(in_button iPhone).getAttribute('aria-label') === '设置 iPhone 快捷指令'"
check "五行的名字上下对齐，右边的按钮和开关右边也对齐（防：一行一个样）" \
  "(() => { const rows = ['浏览器插件', 'iPhone', 'Telegram', 'GitHub 星标', '网页圆钮'].map((name) => $T.row(name)); \
  const same = (list) => new Set(list.map((x) => Math.round(x))).size === 1; \
  return same(rows.map((r) => $T.box(r.querySelector('.set-label')).left)) && same(rows.map((r) => $T.box(r.querySelector('.set-end')).right)); })()"
ab eval "Object.assign($T.fake().phone, { on: true, state: 'denied' })" >/dev/null
expect "iPhone 出了问题：左边黄点、写去哪里改，右边换成「管理」（防：收不到了，这一页还写着好好的）" \
  "$(in_row iPhone)?.dataset.state === 'attention' && $(in_row iPhone).querySelector('.status-mark')?.dataset.state === 'attention' && \
  $(in_desc iPhone)?.includes('系统设置的「提醒事项」') && $(in_button iPhone)?.textContent === '管理'"
ab eval "Object.assign($T.fake().phone, { on: false, state: 'watching' })" >/dev/null
expect "改回关着（检查自己的准备）" "$(in_row iPhone)?.dataset.state === 'off'"

# —— 点进去、回来
ab eval "$T.enter('Telegram')" >/dev/null
expect "点「设置」：到 Telegram 自己那一页，工具栏写它的名字，侧栏还亮着「收集」（防：点进去以后不知道自己在哪）" \
  "$T.title() === 'Telegram 机器人' && !!$T.group('Telegram') && !$T.group('来源') && $T.tab('收集').getAttribute('aria-current') === 'page'"
back="$T.\$('.settings .set-back button')"
check "最上面一颗「收集」回去，字和下面的组标题左边对齐" "$back?.textContent === '收集' && $T.visible($back)"
ab eval "$back.click()" >/dev/null
expect "点「收集」：回到总的那一页" "$T.title() === '收集' && !!$T.group('来源') && !$T.\$('.settings .set-back')"
ab eval "$T.enter('iPhone')" >/dev/null
expect "再点进 iPhone 那一页" "$T.title() === 'iPhone 快捷指令' && !!$T.group('快捷指令')"
ab eval "$T.tab('收集').click()" >/dev/null
expect "点侧栏的「收集」也回得来（防：点了没反应，因为侧栏已经亮着它）" "$T.title() === '收集' && !!$T.group('来源')"
ab eval "$T.enter('浏览器插件')" >/dev/null
expect "再点进插件那一页（检查自己的准备）" "$T.title() === 'Chrome 插件「保存一切」'"
ab eval "$T.\$('.sb [data-leave]').click()" >/dev/null
expect "在里面点侧栏顶上的「返回」：直接出设置（设置里换页不算一步，2026-11-18 用户定）" "$T.title() === '全部推文'"
ab eval "$T.key('Comma', ',')" >/dev/null
expect "再进设置：到「收集」" "$T.title() === '收集' && !!$T.group('来源')"
no_page_errors "从哪里存进来"

# —— 插件那一页：连上、没连上、从没装
# 先重新打开页面：假后台把「上次存」定在打开页面时的 18 分钟前，页面上的「现在」一分钟走一格，
# 前面测了一分多钟的话这里就写「19分钟前」了（整套跑得慢时偶发不过，工单 05）
open_settings_page
enter_settings 收集
expect "重新打开页面、进了「收集」" "$T.title() === '收集' && !!$(in_button 浏览器插件)"
ab eval "$T.enter('浏览器插件')" >/dev/null
expect "插件刚来过：写「已连接」和上次存是什么时候，左边绿勾" \
  "$T.row('插件')?.dataset.state === 'connected' && $T.row('插件').querySelector('.status-mark')?.dataset.state === 'done' && \
  $T.row('插件').textContent.includes('18分钟前保存过内容') && !$T.row('插件').querySelector('button')"
ab eval "$T.settings().plugin = { seenAt: null, savedAt: null }; $T.watch(); $back.click()" >/dev/null
expect "从没连上过：「收集」里那一行写「未安装」，右边「设置」" "$(in_desc 浏览器插件) === '未安装' && $(in_button 浏览器插件)?.textContent === '设置'"
ab eval "$T.enter('浏览器插件')" >/dev/null
expect "点进去：写「未安装」，右边「安装引导」（打开引导在 pluginGuide.sh）" \
  "$T.row('插件')?.dataset.state === 'never' && $T.row('插件').querySelector('button')?.textContent === '安装引导'"
ab eval "$T.settings().plugin = { seenAt: new Date().toISOString(), savedAt: null }" >/dev/null
expect "插件连上了：开着这一页不用刷新，几秒内变成「已连接」，「安装引导」收起来" \
  "$T.row('插件')?.dataset.state === 'connected' && $T.row('插件').textContent.includes('尚未保存过内容') && !$T.row('插件').querySelector('button')"
ab eval "$T.settings().plugin = { seenAt: new Date(Date.now() - 10 * 60000).toISOString(), \
  savedAt: new Date(Date.now() - 60 * 60000).toISOString() }" >/dev/null
expect "插件断开 10 分钟了：写「没连着」和上次连上是什么时候，右边「安装引导」" \
  "$T.row('插件')?.dataset.state === 'away' && $T.row('插件').textContent.includes('未连接 · 上次连接：10分钟前') && \
  $T.row('插件').querySelector('button')?.textContent === '安装引导'"

# 插件是哪一版（插件跟着himind走第 02 张）
ab eval "$T.settings().plugin = { seenAt: new Date().toISOString(), savedAt: null, version: '0.4.5', bundled: '0.4.5' }" >/dev/null
expect "插件报到过：「版本」一行右边写插件的版本，和 himind 附带的一样时不多说（防：不知道 Chrome 里装的是哪一版）" \
  "$T.row('版本')?.querySelector('.set-val')?.textContent === '0.4.5' && !$T.row('版本').querySelector('.set-desc')"
ab eval "$T.settings().plugin = { seenAt: new Date().toISOString(), savedAt: null, version: '0.4.5', bundled: '0.4.10' }" >/dev/null
expect "比 himind 附带的旧：说附带的是哪一版、插件还没更新（按段比，0.4.10 比 0.4.5 新）" \
  "$T.row('版本')?.querySelector('.set-desc')?.textContent === 'himind 附带的是 0.4.10，Chrome 中的插件尚未更新'"
ab eval "$T.settings().plugin = { seenAt: new Date().toISOString(), savedAt: null, version: '0.4.6', bundled: '0.4.7', stuck: true }" >/dev/null
expect "插件为了新版重新加载过、读到的还旧（第 03 张）：请用户重新安装（防：一直写「尚未更新」，用户干等）" \
  "$T.row('版本')?.querySelector('.set-desc')?.textContent === '插件不是从 himind 的插件文件夹安装的，无法自动更新到 0.4.7，请重新安装'"
ab eval "$T.settings().plugin = { seenAt: new Date().toISOString(), savedAt: null, version: null, bundled: '0.4.5' }" >/dev/null
expect "旧插件没报到过版本：不出「版本」这一行（防：写一个空的或编出来的版本）" "$T.row('插件')?.dataset.state === 'connected' && !$T.row('版本')"
no_page_errors "插件那一页"

# —— 来源总表：打开就存那一列（公众号第 05 张、小红书第 04 张、抖音第 04 张、Reddit 第 05 张、YouTube 第 06 张、哔哩哔哩第 10 张、Instagram 第 06 张的自动保存，原来各是一个开关）
ab eval "$back.click()" >/dev/null
src="((id) => $T.\$('.settings [data-source=\"' + id + '\"]'))"
src_desc="((id) => $src(id)?.querySelector('.set-desc')?.textContent)"
auto="((id) => $src(id)?.querySelector('[data-kind-of=auto]'))"
auto_on="((id) => $auto(id)?.getAttribute('aria-checked') === 'true')"
expect "一个网站一行，名字、顺序照来源名单；每行写存些什么（防：插件能存了，设置里还说不支持）" \
  "JSON.stringify($T.\$\$('.settings [data-source]').map((r) => r.querySelector('.set-label').textContent)) \
    === JSON.stringify(['X', '公众号', '小绿书', '小红书', '抖音', 'Reddit', 'YouTube', '哔哩哔哩', 'Instagram', '网页', 'GitHub']) \
  && $src_desc('x') === '推文、推文串、评论、原图' && $src_desc('wechat') === '文章的原版和正文' && $src_desc('xhs') === '图文、视频、显示出来的评论' \
  && $src_desc('reddit') === '帖子、图和视频、评论' && $src_desc('youtube') === '标题、简介、章节、字幕，视频在线播放' && $src_desc('web') === '原版和正文' \
  && $src_desc('bili') === '视频、字幕、动态、专栏、显示出来的评论' \
  && $src_desc('github') === '封面、简介、说明书'"
check "列头三个：打开就存、下载图片、下载视频，每一列的勾都在列头正下方（防：看不出勾的是哪一样）" \
  "(() => { const mid = (el) => { const b = $T.box(el); return Math.round(b.left + b.width / 2); }; \
  const heads = $T.\$\$('.set-source-head [role=columnheader]').slice(1); \
  return heads.map((h) => h.textContent).join() === '打开就存,下载图片,下载视频' && ['auto', 'images', 'videos'].every((kind, i) => \
    $T.\$\$('.settings [data-kind-of=' + kind + '] > :first-child').every((box) => Math.abs(mid(box) - mid(heads[i])) <= 1)); })()"
check "打开就存默认都不勾（防：一装上插件就把看过的全存进来）；X、小绿书、网页、GitHub 只能点按钮存，那一格是一道短横，读屏念「不支持」" \
  "['wechat', 'xhs', 'douyin', 'reddit', 'youtube', 'bili', 'ins'].every((id) => $auto(id)?.getAttribute('aria-checked') === 'false') && \
  ['x', 'wxnote', 'web', 'github'].every((id) => !$auto(id) && $src(id).querySelector('i[role=img]')?.getAttribute('aria-label').endsWith('：打开就存，不支持'))"
check "读屏念得出是哪个网站的哪一样" "$auto('xhs').getAttribute('aria-label') === '小红书：打开就存'"
auto_save() {  # 来源编号 设置里的名字 关着的小字 开着的小字
  ab eval "window.__others = JSON.stringify(['wechat', 'xhs', 'douyin', 'reddit', 'youtube', 'bili', 'ins'].filter((id) => id !== '$1').map($auto_on)); \
  $auto('$1').click()" >/dev/null
  expect "勾上「$1」的打开就存：后台记成开，小字写清会存到哪些，别的网站不跟着变（防：点一个勾两个都开了；开了才发现刷过的全存了）" \
    "$auto_on('$1') && $T.settings().$2 === true && $src_desc('$1') === '$4' && \
    JSON.stringify(['wechat', 'xhs', 'douyin', 'reddit', 'youtube', 'bili', 'ins'].filter((id) => id !== '$1').map($auto_on)) === window.__others"
  ab eval "$T.settings().rejectChange = '磁盘已满'; $auto('$1').click()" >/dev/null
  expect "「$1」后台没存上：勾退回开着，这一行写为什么，别的行不写（防：以为关上了，其实插件还在自动存）" \
    "$auto_on('$1') && $src_desc('$1') === '保存失败：磁盘已满' && $T.\$\$('.settings [data-tone=error]').length === 1 && $T.settings().$2 === true"
  ab eval "$T.settings().rejectChange = null; $auto('$1').click()" >/dev/null
  expect "「$1」再点一下去掉：后台记成关，小字换回存些什么" "!$auto_on('$1') && $T.settings().$2 === false && $src_desc('$1') === '$3'"
}
auto_save wechat wechatAutoSave '文章的原版和正文' '文章的原版和正文'
auto_save xhs xhsAutoSave '图文、视频、显示出来的评论' '图文、视频、显示出来的评论'
auto_save douyin douyinAutoSave '视频、图文、显示出来的评论' '推荐页里刷到的每一条都会保存'
auto_save reddit redditAutoSave '帖子、图和视频、评论' '列表中浏览过的帖子不会保存'
auto_save youtube youtubeAutoSave '标题、简介、章节、字幕，视频在线播放' 'Shorts 里刷到的每一条都会保存'
auto_save bili biliAutoSave '视频、字幕、动态、专栏、显示出来的评论' '自动连播到的视频也会保存，列表中浏览过的不会'
auto_save ins insAutoSave '图片和视频的地址几天后失效，不下载则届时无法查看' '短视频里刷到的每一条都会保存，首页浏览过的不会'
no_page_errors "打开就存"

# 收件箱里的推文（公众号这条线第 17 张，样子照第 12 张 2026-12-09 看定的）：不写在 X 那一行里，它不管平常在 X 上看的
tweet_switch="$T.row('收件箱里的推文自动保存')?.querySelector('[role=switch]')"
tweet_desc="$(in_desc 收件箱里的推文自动保存)"
expect "表下面一行「收件箱里的推文」，开关默认关，说明写点推文上的按钮保存（防：一装上插件，在 X 上看的推文也存）" \
  "$tweet_switch?.getAttribute('aria-checked') === 'false' && $tweet_desc === '关闭时，点推文上的按钮保存' \
  && $T.row('收件箱里的推文自动保存').querySelector('.set-label')?.textContent === '收件箱里的推文' \
  && $T.row('收件箱里的推文自动保存').previousElementSibling === $T.\$('.settings .set-sources')"
ab eval "$tweet_switch.click()" >/dev/null
expect "打开：说明写清只存收件箱里打开的，后台记成开，公众号那个勾不跟着变" \
  "$tweet_switch?.getAttribute('aria-checked') === 'true' && $tweet_desc === '从收件箱打开的推文即保存；在 X 上浏览的推文不会自动保存' \
  && $T.settings().inboxTweetAutoSave === true && !$auto_on('wechat')"
ab eval "$T.settings().rejectChange = '磁盘已满'; $tweet_switch.click()" >/dev/null
expect "后台没存上：开关退回开着，说明写为什么，只写在这一行" \
  "$tweet_switch?.getAttribute('aria-checked') === 'true' && $tweet_desc === '保存失败：磁盘已满' && $src_desc('wechat') === '文章的原版和正文'"
ab eval "$T.settings().rejectChange = null; $tweet_switch.click()" >/dev/null
expect "再点一下关上：后台记成关" "$tweet_switch?.getAttribute('aria-checked') === 'false' && $T.settings().inboxTweetAutoSave === false"
no_page_errors "收件箱里的推文自动保存"

# —— 没下成的图片和重试
ab eval "Object.assign($T.settings().downloads, { failed: 3, reasons: [{ reason: '无法连接网络', count: 2 }, { reason: '原网站上已没有此文件（404），原内容可能已被删除', \
  count: 1 }] }); $T.tab('关于').click()" >/dev/null
expect "换一页" "$T.title() === '关于'"
ab eval "$T.tab('收集').click()" >/dev/null
expect "有没下成的：总表下面「下载状态」里一行写一共几张下载失败，下面按原因写几张，右边「重试」" \
  "$T.row('重试')?.querySelector('.set-label').textContent === '3 张图片下载失败' && \
  $T.row('重试').querySelector('.set-desc').textContent === '无法连接网络 2 张，原网站上已没有此文件（404），原内容可能已被删除 1 张' && \
  $T.row('重试').querySelector('.button').textContent === '重试' && $T.group('下载状态').previousElementSibling === $T.group('来源')"
# 后台回得比每秒问一回的还慢（检查里 0.1 秒问一回，这里 0.3 秒才回）：下完了也要读得到，不能一直转（待定第 220 张）
ab eval "window.__fakeShell.wait = 300; $T.row('重试').querySelector('.button').click()" >/dev/null
expect "点「重试」：发给后台，按钮转圈，写正在重新下载、还剩几张" \
  "$T.fake().sent.some((m) => m.type === 'request' && m.method === 'POST' && m.path === '/v1/downloads/retry') && \
  $T.row('重试').querySelector('.button').getAttribute('aria-busy') === 'true' && $T.row('重试').textContent.includes('正在重新下载剩余 3 张')"
ab eval "$T.settings().settleRetry(true)" >/dev/null
expect "下完了：「重试」那一行收起，右下角说一声「图片已全部下载」" \
  "!$T.row('重试') && [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('图片已全部下载'))"
ab eval "window.__fakeShell.wait = 0" >/dev/null
no_page_errors "重试"

# —— 图片清晰度：拖的时候跟手，松手才存；键盘一格存一回；存不上退回去
num="$T.row('图片清晰度').querySelector('.set-num').textContent"
clear_desc="$T.row('图片清晰度').querySelector('.set-desc').textContent"
check "滑块：默认 80，两头写「节省空间」「高清」，旁边写约为原图的多少（和原图比，不和哪一档比）" \
  "$T.slider().value === '80' && $num === '80' && $T.\$('.settings .slider-ends').textContent === '节省空间高清' && $clear_desc === '约为原图的 15%'"
check "滑块的范围是 70～95，读屏念得出管的是什么、现在多少" \
  "$T.slider().min === '70' && $T.slider().max === '95' && $T.slider().getAttribute('aria-label') === '图片清晰度' && \
  $T.slider().getAttribute('aria-valuetext') === '80，约为原图的 15%'"
ab eval "$T.slider().scrollIntoView({ block: 'center' })" >/dev/null
expect "滑块在窗口里看得见（按位置拖之前先滚过来：这一页比窗口长）" \
  "(() => { const b = $T.slider().getBoundingClientRect(); return b.top >= 0 && b.bottom <= innerHeight; })()"
# 前面打开就存那几段已经存过几回，这里只数滑块存的
ab eval "window.__put0 = $T.puts().length" >/dev/null
move_to "$T.at(80)"
ab mouse down >/dev/null
move_to "$T.at(88)"
expect "按住拖到 88：数字、约为原图的多少跟着手变" "$num === '88' && $clear_desc === '约为原图的 25%'"
check "拖着的时候还没存（松手才存，不是每一帧都写后台）" "$T.puts().length === window.__put0"
move_to "$T.at(90)"
ab mouse up >/dev/null
expect "松手：存一回，存的是 90；后台记的就是 90" \
  "$T.puts().length === window.__put0 + 1 && $T.puts().at(-1).body === '{\"image_quality\":90}' && $T.settings().imageQuality === 90"
check "拖过的那一段是强调色（--fill 跟着值走）" "$T.slider().style.getPropertyValue('--fill') === '80%'"
ab eval "$T.slider().focus()" >/dev/null
ab press ArrowRight >/dev/null
expect "键盘 → 挪一格：马上存，数字是 91" "$T.settings().imageQuality === 91 && $T.puts().length === window.__put0 + 2 && $num === '91'"
ab press End >/dev/null
expect "End 到最高清 95" "$T.settings().imageQuality === 95 && $T.slider().value === '95'"
ab press Home >/dev/null
expect "Home 到最省空间 70" "$T.settings().imageQuality === 70 && $clear_desc === '约为原图的 10%'"
check "键盘挪到的滑块：圆钮外面一圈焦点色（浏览器读不出圆钮的样子，看它在键盘焦点上、圆钮那条样式在）" \
  "$T.slider().matches(':focus-visible') && $T.thumbRule(':focus-visible').includes('var(--c-focus)')"
ab eval "$T.settings().rejectChange = '磁盘空间不足'" >/dev/null
ab press ArrowRight >/dev/null
expect "后台没存上：滑块退回后台记着的 70，行里用红字写为什么（不装作存好了）" \
  "$T.slider().value === '70' && $clear_desc === '保存失败：磁盘空间不足，仍为 70' && \
  $T.css($T.row('图片清晰度').querySelector('[data-tone=error]'), 'color') === $T.color('--c-danger-text')"
ab eval "$T.settings().rejectChange = null" >/dev/null
ab press ArrowRight >/dev/null
expect "再挪一格存上了：红字没了" "$T.settings().imageQuality === 71 && !$T.row('图片清晰度').querySelector('[data-tone=error]')"
ab eval "$T.fake().setOnline(false)" >/dev/null
expect "后台没开：顶上说一句，几行都写看不到状态，滑块、勾、开关都点不了" \
  "$T.\$('.settings .set-offline')?.textContent.includes('无法连接后台') === true && $T.slider().disabled && $(in_desc Telegram) === '无法连接后台，无法显示状态' && \
  $T.\$\$('.settings :is([role=checkbox], [role=switch])').every((one) => one.disabled)"
ab eval "$T.fake().setOnline(true)" >/dev/null
expect "后台起来：自己接上，滑块又能拖，还是 71" "!$T.\$('.settings .set-offline') && !$T.slider().disabled && $T.slider().value === '71'"
no_page_errors "图片清晰度"

# —— Tab 的顺序、读屏念的名字
check "能按的都有名字（读屏念得出来），都能用 Tab 挪到" \
  "$T.\$\$('.settings :is(button, input, a)').every((el) => (el.getAttribute('aria-label') || el.textContent.trim()) && el.tabIndex >= 0)"
ab eval "$T.row('Telegram').querySelector('.set-end button').focus()" >/dev/null
at="(document.activeElement?.closest('[data-source]')?.dataset.source ?? '') + ':' + (document.activeElement?.dataset.kindOf ?? '')"
next() { ab press Tab >/dev/null; check "再按 Tab 到$1" "$2"; }
next "「GitHub 星标」那一行的按钮" "document.activeElement === $(in_button 'GitHub 星标')"
next "网页圆钮的开关" "document.activeElement === $T.row('网页圆钮')?.querySelector('[role=switch]')"
next "「来源」标题后面的 ⓘ（键盘也读得到说明）" "document.activeElement === $T.group('来源')?.querySelector('.set-info')"
next "「下载图片和视频」的开关（照从上到下的顺序）" "document.activeElement === $T.row('下载媒体')?.querySelector('[role=switch]')"
next " X 的图片（打开就存那一格没有勾，跳过）" "$at === 'x:images'"
next " X 的视频" "$at === 'x:videos'"
next "公众号的打开就存：一行从左到右、再下一行" "$at === 'wechat:auto'"
ab eval "window.__stops = []" >/dev/null
for i in {1..21}; do
  ab press Tab >/dev/null
  ab eval "window.__stops.push($at)" >/dev/null
done
check "接着 21 下依次走完剩下的勾，做不到的格子都跳过，最后到收件箱那一行的开关" \
  "window.__stops.join(' ') === 'wechat:images wechat:videos wxnote:images xhs:auto xhs:images xhs:videos \
douyin:auto douyin:videos reddit:auto reddit:images reddit:videos \
youtube:auto bili:auto bili:images bili:videos ins:auto ins:images ins:videos web:images github:images :' && \
  document.activeElement === $tweet_switch || (console.log(window.__stops.join(' ')), false)"
ab eval "window.__stops = []" >/dev/null
for i in 1 2 3; do  # 中间经过下面几组标题后面的 ⓘ（「下载状态」那一组有时不出来），最多三下
  ab press Tab >/dev/null
  [[ $(ab eval "window.__stops.push(document.activeElement); document.activeElement === $T.slider()") == true ]] && break
done
check "再按 Tab：经过下面几组标题后面的 ⓘ，到图片清晰度的滑块" \
  "window.__stops.at(-1) === $T.slider() && window.__stops.slice(0, -1).every((el) => el.classList.contains('set-info'))"
no_page_errors "收集"
