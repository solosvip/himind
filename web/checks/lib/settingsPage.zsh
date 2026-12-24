# 设置那几页的检查脚本共用的（browserCheck.sh 引进来）：开页、装上小工具（settingsHelpers.js，$T）、进设置、换一页。
# 各自从这里开页，不靠前一个脚本留下的：它们分在不同的机器、不同的浏览器里跑
open_settings_page() {
  ab open "http://127.0.0.1:$port/web/index.html" >/dev/null
  browser_open=1
  ab wait --fn "window.__fakeShell?.loaded === true && !!document.querySelector('.item-row')" >/dev/null 2>&1 || true
  ab eval "$long_toasts$(cat $here/settingsHelpers.js)" >/dev/null
  T=window.__set
}
# 点侧栏底部的齿轮进设置，再到写着的那一页（侧栏换成设置的以后才点得到，分两回）
enter_settings() {
  ab eval "$T.\$('[data-foot=settings]').click()" >/dev/null
  ab eval "$T.tab('$1').click()" >/dev/null
}
# 在设置里换一页（点侧栏那一行）
to_tab() { ab eval "$T.tab('$1').click()" >/dev/null; }
# 到「收集」里点进去的那一页：浏览器插件、iPhone、Telegram、GitHub 星标
enter_entrance() {
  ab eval "$T.tab('收集').click()" >/dev/null
  ab eval "$T.enter('$1')" >/dev/null
}
