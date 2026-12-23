# 全链路检查的一段（媒体下载第 01 张）：在设置「收集」里关掉「下载图片和视频」，再存一条带图的；窗口里的图直接从原网站（本机的小网页服务）拿来显示，
# 资料库里没有这张图，内容.md 写原地址。跑检查.sh 拼进来跑（source），接在哪一段后面都行，但它关了下载、不再打开，后面别放要下图的段；
# 跑完停在设置「备份」（Linux 上 还原.sh 接着）。
# 用它的 ev、expect、save、$cell、$rows、$author、$library、$work、$agent_port、$media_port。
media_switch="document.querySelector('.settings [data-row=下载媒体] [role=switch]')"
ev "document.querySelector('[data-foot=settings]')?.click(); true" >/dev/null  # 已经在设置里的没有这颗按钮
expect "设置开着" "!!document.querySelector('.sb [data-tab=收集]')"
ev "document.querySelector('.sb [data-tab=收集]').click(); true" >/dev/null
expect "到设置的「收集」：「下载图片和视频」开着（开头经本地接口打开的）" "$media_switch?.getAttribute('aria-checked') === 'true'"
ev "$media_switch.click(); true" >/dev/null
expect "关掉「下载媒体」：图片清晰度那一组跟着变淡" \
  "$media_switch.getAttribute('aria-checked') === 'false' && document.querySelector('.settings [data-group=图片]')?.hasAttribute('data-off') === true"
curl -s --max-time 2 "http://127.0.0.1:$agent_port/v1/settings" >$work/设置.json
python3 -c "import json,sys; kept = json.load(open(sys.argv[1]))['media_download']
sys.exit(0 if kept == {'enabled': False, 'images': ['x'], 'videos': ['x']} else 1)" $work/设置.json \
  || { print -r -- "✗ 关掉「下载媒体」后台没记下：$(cat $work/设置.json)"; exit 1; }
print -r -- "✓ 关掉「下载媒体」：经外框转到后台，后台记下了（防：网页里关了，后台照旧在下）"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
save 9011 e2e_remote "全链路检查：不下载的一条" "http://127.0.0.1:$media_port/photo.jpg" "http://127.0.0.1:$media_port/clip.mp4"
expect "回到列表，不下载的那条在最上面，列表里的图是原网站的" \
  "($author)(${rows}[0]) === '@e2e_remote' && ${rows}[0].querySelector('.tw-media img')?.src === 'http://127.0.0.1:$media_port/photo.jpg'"
ev "${rows}[0].click(); true" >/dev/null
expect "打开它：详情里的图在真窗口里从原网站拿来显示（防：关着下载，窗口里什么都看不到）" \
  "(() => { const img = ($cell)(0)?.querySelector('img'); return !!img && img.complete && img.naturalWidth === 600
    && img.src === 'http://127.0.0.1:$media_port/photo.jpg'; })()"
expect "动图也从原网站放" \
  "(() => { const v = ($cell)(1)?.querySelector('video'); return !!v && v.src === 'http://127.0.0.1:$media_port/clip.mp4' && v.readyState >= 2; })()"
kept=( $library/收藏/X/@e2e_remote/*/图片/*(N) )
(( ${#kept} == 0 )) || { print -r -- "✗ 关着下载还是把图存进了资料库：${kept[1]}"; exit 1; }
remote_md=( $library/收藏/X/@e2e_remote/*/内容.md(N) )
(( ${#remote_md} == 1 )) && grep -qF "](http://127.0.0.1:$media_port/photo.jpg)" ${remote_md[1]} \
  || { print -r -- "✗ 不下载的那条，内容.md 没写原地址：${remote_md[1]:-找不到}"; exit 1; }
print -r -- "✓ 不下载：资料库里没有这条的图，内容.md 写原地址（防：关着也占地方，或者 AI 读到一张不存在的本地图）"
# 还原那一段（还原.sh）接着上面备份那几段，在设置「备份」里开始：回到那里
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
expect "回到设置" "!!document.querySelector('.sb [data-tab=备份]')"
ev "document.querySelector('.sb [data-tab=备份]').click(); true" >/dev/null
expect "回到设置「备份」" "document.querySelector('.list-pane .tb-h')?.textContent === '备份'"
