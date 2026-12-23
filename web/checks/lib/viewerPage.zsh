# 看大图、详情里的视频、右键菜单那几个检查脚本开页用（browserCheck.sh 引进来）：各自开自己的页，不接着前一个脚本留下的。
# 开好以后有三套小工具（viewerHelpers.js）：$P 看大图，$V 详情里的视频，$D 详情里的右键；$V.webm 是一小段能放的视频
open_viewer() {
  ab set viewport 1440 900 >/dev/null
  open_shell ""
  ab eval "$(cat $here/viewerHelpers.js)" >/dev/null
  P=window.__qv V=window.__vd D=window.__dm
  ab wait --fn "typeof $V.webm === 'string'" >/dev/null 2>&1 || true
}
# 用真鼠标点第几个视频的播放按钮（先静音、循环，免得放完了）
play_one() {
  local at=$(ab eval "$V.player($1).muted = true; $V.player($1).loop = true; $V.xy($V.startButton($1))" | tail -1 | tr -d '"')
  ab mouse move ${=at} >/dev/null
  ab mouse down >/dev/null
  ab mouse up >/dev/null
}
