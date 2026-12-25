# 网页检查：设置「收集」里下载图片、下载视频那两列（媒体下载第 01 张；browserCheck.sh 拼进来跑，接在 importOldTweets.sh 后面，用 settingsPage.sh 的 $T）。
# 看：总开关在总表上面，每个来源一行，右边「下载图片」「下载视频」两个勾（待定第 59 张），做不到的是一道短横；说明写清不下的代价和视频多大；
# 关掉总开关勾选变淡、图片清晰度那一组变淡写「未开启图片下载」；去掉 X 的图片也一样、去掉视频不影响；点了马上存，没存上退回去、说为什么。
# Instagram（Instagram这条线第 04 张）默认就勾着、不看总开关：那一行说为什么要下载，去掉勾先问一声、取消什么都不变，去掉以后写到时候会怎样。
# 假后台照升级上来的资料库摆：开着、只勾 X 和 Instagram（fakeSettings.ts）；看完 Instagram 把它两格的勾去掉，后面照只勾 X 看。每个 ✓ 后面写着它防什么问题。
media_row="$T.row('下载媒体')"
media_switch="$media_row?.querySelector('[role=switch]')"
media_rows="$T.\$\$('.settings [data-source]')"
media_source="((id) => $T.\$('.settings [data-source=\"' + id + '\"]'))"
media_none="((id, what) => !!$media_source(id).querySelector('i[aria-label\$=\"' + what + '，不支持\"]'))"
media_tick="((id, kind) => $media_source(id).querySelector('[data-kind-of=' + kind + ']'))"
media_on="((id, kind) => $media_tick(id, kind).getAttribute('aria-checked') === 'true')"
media_saves="$T.sent('request').filter((m) => m.path === '/v1/settings' && m.method === 'PUT' && m.body.includes('media_download'))"
quality_off="($T.group('图片')?.hasAttribute('data-off') === true && $T.row('图片清晰度').textContent.includes('未开启图片下载') && $T.\$('.settings [data-group=\"图片\"] .set-card').inert)"

# 已经下好的先摆成 0、没有要补的：这一段只看开关和勾，开关一动就弹的补不补、删不删在 backfill.sh 里看
ab eval "$T.settings().backfill.local = { bytes: 0, files: 0 }; $T.tab('收集').click()" >/dev/null
expect "总开关写「下载图片和视频」，升级上来的照旧开着" "$media_row?.querySelector('.set-label').textContent === '下载图片和视频' && $media_switch.getAttribute('aria-checked') === 'true'"
check "说明（标题后面的 ⓘ）写清不下的代价、视频多大、头像照存（防：关了才发现原帖删了图也没了）" \
  "(() => { const note = $T.group('来源').querySelector('.set-info').getAttribute('aria-label'); return note.includes('原网站已删除') && note.includes('没有网络') && \
  note.includes('语义搜索') && note.includes('720p') && note.includes('17 MB') && note.includes('头像'); })()"
media_ticked="$media_rows.filter((row) => row.querySelector('[data-kind-of=images], [data-kind-of=videos]'))"
check "能下的来源右边「下载图片」「下载视频」各一个勾，做不到的那一格是一道短横（防：以为是自己漏设了）；读屏念得出是哪个来源的" \
  "JSON.stringify($media_ticked.map((row) => row.dataset.source)) === \
  JSON.stringify(['x', 'wechat', 'wxnote', 'xhs', 'douyin', 'reddit', 'bili', 'ins', 'web', 'github']) && \
  $media_tick('x', 'videos').getAttribute('aria-label') === 'X：下载视频' && $media_none('wxnote', '下载视频') && $media_none('douyin', '下载图片') && \
  $media_none('youtube', '下载图片') && $media_none('youtube', '下载视频') && $media_tick('bili', 'videos').getAttribute('aria-label') === '哔哩哔哩：下载视频' && \
  $media_none('web', '下载视频') && $media_none('github', '下载视频')"
check "几行的勾上下对齐（防：小字长短不一把勾挤歪了）" \
  "['images', 'videos'].every((kind) => \
  new Set($media_rows.map((row) => row.querySelector('[data-kind-of=' + kind + ']')).filter(Boolean) \
    .map((one) => Math.round(one.getBoundingClientRect().left))).size === 1)"
check "X、Instagram 的图片、视频都勾着，别的能下的都没勾着、都点得了（升级上来的照旧只勾 X，Instagram 默认就下）" \
  "['images', 'videos'].every((kind) => $media_rows.map((row) => row.dataset.source).filter((id) => $media_tick(id, kind)).every((id) => \
  !$media_tick(id, kind).disabled && $media_on(id, kind) === (id === 'x' || id === 'ins')))"

# —— Instagram：原地址几天就失效，默认就下
ins_desc="$media_source('ins').querySelector('.set-desc').textContent"
media_ask="document.querySelector('.confirm-backdrop:not([data-leaving]) .confirm')"
media_answer="((which) => $media_ask.querySelector('[data-answer=' + which + ']').click())"
media_local_asked="$T.settings().backfill.asked.filter((one) => one.path.includes('local')).length"
check "那一行说清为什么要下载、不下会怎样（防：几天后图没了，才知道当初要下载）" "$ins_desc === '图片和视频的地址几天后失效，不下载则届时无法查看'"
ab eval "$media_switch.click()" >/dev/null
expect "关掉总开关：Instagram 两格照旧勾着、点得了，别的变淡；开关那一行点名说它还在下，图片清晰度照常能调（防：以为什么都不下了，它还在下）" \
  "$media_switch.getAttribute('aria-checked') === 'false' && $media_row.textContent.includes('仅记录原地址，查看时从原网站获取；Instagram 仍按下列选择下载') \
  && ['images', 'videos'].every((kind) => $media_on('ins', kind) && !$media_tick('ins', kind).disabled) && $media_tick('x', 'images').disabled \
  && !$T.group('图片').hasAttribute('data-off')"
ab eval "$T.settings().backfill.local = { bytes: 5000000, files: 3 }; window.__saves = $media_saves.length; window.__locals = $media_local_asked; \
  $media_tick('ins', 'videos').click()" >/dev/null
expect "去掉视频的勾：先问一声，写明几天后会怎样，焦点在「取消」上；还没存（防：手一滑去掉了，以后存的视频几天后全放不了）" \
  "$media_ask?.querySelector('.confirm-title').textContent === '停止下载 Instagram 的视频？' \
  && $media_ask.textContent.includes('地址几天后失效') && $media_ask.textContent.includes('几天后无法播放视频') \
  && $media_ask.querySelector('[data-answer=yes]').textContent === '停止下载' && document.activeElement === $media_ask.querySelector('[data-answer=no]') \
  && $media_saves.length === window.__saves"
ab eval "$media_answer('no')" >/dev/null
expect "取消：什么都不变" "!document.querySelector('.confirm-backdrop') && $media_on('ins', 'videos') && $media_saves.length === window.__saves"
ab eval "$media_tick('ins', 'videos').click()" >/dev/null
expect "再点又问（检查自己的准备）" "!!$media_ask"
ab eval "$media_answer('yes')" >/dev/null
expect "答应了：去掉，那一行改说到时候会怎样；不问已经下好的删不删（防：顺手点了删除，那几段再也看不到）" \
  "$T.settings().mediaDownload.videos.join() === 'x' && !$media_on('ins', 'videos') && $ins_desc === '视频地址几天后失效，届时无法播放' \
  && !document.querySelector('.confirm-backdrop') && $media_local_asked === window.__locals"
ab eval "$media_tick('ins', 'images').click()" >/dev/null
expect "图片也一样先问" "$media_ask?.querySelector('.confirm-title').textContent === '停止下载 Instagram 的图片？'"
ab eval "$media_answer('yes')" >/dev/null
expect "两格都去掉：那一行写几天后只剩第一张图和文字，开关那一行不再点名" \
  "$ins_desc === '图片和视频的地址几天后失效，届时只能查看第一张图片和文字' && !$media_row.textContent.includes('Instagram') && $quality_off"
ab eval "$T.settings().backfill.local = { bytes: 0, files: 0 }; $media_switch.click()" >/dev/null
expect "打开总开关：Instagram 不跟着又勾上，只勾着 X（检查自己的准备：后面照只勾 X 看）" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x'], videos: ['x'] }) && !$media_on('ins', 'images')"

ab eval "$media_tick('xhs', 'images').click()" >/dev/null
expect "勾上小红书的图片：马上存进后台" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x', 'xhs'], videos: ['x'] }) && $media_on('xhs', 'images')"
ab eval "$media_tick('xhs', 'images').click()" >/dev/null
expect "再去掉：回到只勾 X" "JSON.stringify($T.settings().mediaDownload.images) === JSON.stringify(['x']) && !$media_on('xhs', 'images')"
ab eval "$media_tick('xhs', 'videos').click()" >/dev/null
expect "勾上小红书的视频：马上存进后台（防：勾得上、存不进去）" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x'], videos: ['x', 'xhs'] }) && $media_on('xhs', 'videos')"
ab eval "$media_tick('xhs', 'videos').click()" >/dev/null
expect "再去掉视频：回到只勾 X" "JSON.stringify($T.settings().mediaDownload.videos) === JSON.stringify(['x']) && !$media_on('xhs', 'videos')"
ab eval "$media_tick('wechat', 'videos').click()" >/dev/null
expect "勾上公众号的视频：马上存进后台（防：勾得上、存不进去）" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x'], videos: ['x', 'wechat'] }) && $media_on('wechat', 'videos')"
ab eval "$media_tick('wechat', 'videos').click()" >/dev/null
expect "再去掉视频：回到只勾 X" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x'], videos: ['x'] }) && !$media_on('wechat', 'videos')"
ab eval "$media_tick('wechat', 'images').click()" >/dev/null
expect "勾上公众号的图片：马上存进后台" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x', 'wechat'], videos: ['x'] }) && $media_on('wechat', 'images')"
ab eval "$media_tick('wechat', 'images').click()" >/dev/null
expect "再去掉：回到只勾 X" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x'], videos: ['x'] }) && !$media_on('wechat', 'images')"
ab eval "$media_tick('douyin', 'videos').click()" >/dev/null
expect "勾上抖音的视频：马上存进后台" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x'], videos: ['x', 'douyin'] }) && $media_on('douyin', 'videos')"
ab eval "$media_tick('douyin', 'videos').click()" >/dev/null
expect "再去掉：回到只勾 X" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x'], videos: ['x'] }) && !$media_on('douyin', 'videos')"
ab eval "$media_tick('bili', 'videos').click()" >/dev/null
expect "勾上哔哩哔哩的视频：马上存进后台（防：勾得上、存不进去）" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x'], videos: ['x', 'bili'] }) && $media_on('bili', 'videos')"
ab eval "$media_tick('bili', 'videos').click()" >/dev/null
expect "再去掉：回到只勾 X" \
  "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x'], videos: ['x'] }) && !$media_on('bili', 'videos')"
check "开着下载：图片清晰度照常能调" "!$T.group('图片').hasAttribute('data-off') && /约为原图的/.test($T.row('图片清晰度').textContent)"

ab eval "$media_switch.click()" >/dev/null
expect "关掉总开关：马上存进后台，勾着的来源照旧记着（防：关了再开，勾选都没了）" "$T.settings().mediaDownload.enabled === false && JSON.stringify(JSON.parse($media_saves.at(-1).body).media_download) === JSON.stringify({ enabled: false, images: ['x'], videos: ['x'] }) && $media_switch.getAttribute('aria-checked') === 'false'"
expect "关着：说什么都不下、只记原地址，那两列的勾变淡点不了，打开就存照旧能勾；GitHub 的图片不看总开关，照样点得了（防：关了下载，自动保存也改不了）" \
  "$media_row.textContent.includes('仅记录原地址，查看时从原网站获取') \
  && $T.\$\$('.settings [data-source]:not([data-source=ins], [data-source=github]) :is([data-kind-of=images], [data-kind-of=videos])') \
  .every((one) => one.disabled) && \
  !$media_tick('github', 'images').disabled && \
  !$media_source('xhs').querySelector('[data-kind-of=auto]').disabled"
check "关着：图片清晰度那一组变淡、拖不了，写「未开启图片下载」（防：白调）" "$quality_off"
ab eval "$media_switch.click()" >/dev/null
expect "再打开：X 还勾着，清晰度那一组回来" "$T.settings().mediaDownload.enabled === true && $media_on('x', 'images') && $media_on('x', 'videos') && !$T.group('图片').hasAttribute('data-off')"

ab eval "$media_tick('x', 'videos').click()" >/dev/null
expect "只去掉 X 的视频：图片照旧勾着、清晰度那一组照常能调（防：两样绑在一起，想留图片只好连视频一起下）" "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: ['x'], videos: [] }) && !$media_on('x', 'videos') && $media_on('x', 'images') && !$T.group('图片').hasAttribute('data-off')"
ab eval "$media_tick('x', 'videos').click()" >/dev/null
expect "再勾上视频（等存好）" "$media_on('x', 'videos') && $T.settings().mediaDownload.videos.join() === 'x' && !$media_tick('x', 'images').disabled"
ab eval "$media_tick('x', 'images').click()" >/dev/null
expect "去掉 X 的图片：哪个来源都不下图片了，清晰度那一组变淡；视频照旧勾着" "JSON.stringify($T.settings().mediaDownload) === JSON.stringify({ enabled: true, images: [], videos: ['x'] }) && !$media_on('x', 'images') && $media_on('x', 'videos') && $quality_off"
ab eval "$media_tick('x', 'images').click()" >/dev/null
expect "再勾上图片" "$media_on('x', 'images') && $T.settings().mediaDownload.images.join() === 'x' && !$T.group('图片').hasAttribute('data-off')"

ab eval "$T.settings().rejectChange = '磁盘空间不足'; $media_switch.click()" >/dev/null
expect "没存上：开关退回开着，行里红字说为什么（防：以为关了，其实还在下）" "$media_switch.getAttribute('aria-checked') === 'true' && $media_row.querySelector('[data-tone=error]')?.textContent === '保存失败：磁盘空间不足' && $T.settings().mediaDownload.enabled === true"
ab eval "$T.settings().rejectChange = null" >/dev/null
no_page_errors "下载媒体"
