# 全链路检查的一段（第 10 张工单）：打开带原图和动图的一条，原图、动图从资料库经 himind:// 读出来，画得出、放得动。
# 跑检查.sh 拼进来跑（source），用它的 save、expect、check、$rows、$author、$cell、$media_port、$ratios_ok。图由本机的小网页服务给（后台 --offline 只连本机）。
save 9005 e2e_media "全链路检查：带原图和动图的一条" "http://127.0.0.1:$media_port/photo.jpg" "http://127.0.0.1:$media_port/clip.mp4"
expect "带图的那条出现在最上面" "($author)(${rows}[0]) === '@e2e_media'"
ev "${rows}[0].click(); true" >/dev/null
cell="(n) => document.querySelectorAll('.tweet-detail > .tw-media .tw-media-cell')[n]"
expect "打开它：详情里的原图画出来了，是资料库里那张原尺寸的（防：详情的图读不到、只能看缩略图）" \
  "(() => { const img = ($cell)(0)?.querySelector('img'); return !!img && img.complete && img.naturalWidth === 600
    && img.src.startsWith('himind://files/item/'); })()"
# 没过时印出 video 当时的样子（待定第 176 张：只印 false，分不清是载不进来、载进来没放、还是放了时间不走）
expect "动图在真窗口里放得动：经 himind:// 读 MP4、按段要也回得对（防：WKWebView 里动图只剩一块灰）" "(() => { const v = ($cell)(1)?.querySelector('video'); \
const ok = !!v && v.src.startsWith('himind://files/item/') && v.readyState >= 2 && v.videoWidth === 64 && !v.paused && v.currentTime > 0; \
return ok || JSON.stringify(v && { src: v.src.slice(0, 40), ready: v.readyState, net: v.networkState, error: v.error?.code ?? null, \
paused: v.paused, time: v.currentTime, width: v.videoWidth }); })()"
check "详情里图和动图的块，高都对得上各自的比例（防：苹果的内核把按比例定的高算错，图下面多出一截浅灰）" "$ratios_ok"
