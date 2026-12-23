# 设计规范页（design.html）那三个检查共用的：开页、装上小工具（$P）、真鼠标的几个动作。
# partsPage、partsFloat、partsFeedback 各自从这里开页，谁也不靠谁留下的，能放在三台机器上同时跑（原来连着跑，三个合起来是整套里最长的一串）。
# browserCheck.sh 开头 source 进来；这个文件夹里放共用的，不是一个个检查，不用写进 chains。

open_design_page() {
  ab set viewport 1440 900 >/dev/null  # 自己设窗口大小：同一个浏览器里前一串可能改过
  ab open "http://127.0.0.1:$port/web/design.html" >/dev/null
  browser_open=1
  ab wait --fn "!!document.querySelector('[data-part=\"list-row\"]')" >/dev/null 2>&1 || true
  ab eval "$(cat $here/partsHelpers.js)" >/dev/null
  P=window.__parts
}

# 真鼠标：挪开（左上角是页面留白，什么都没碰到）、挪到某个零件正中（会先把它滚进来）
mouse_away() { ab mouse move 4 4 >/dev/null; sleep 0.2; }
mouse_to() {
  local xy
  xy=$(ab eval "$P.center($1)")
  xy=${xy//\"/}
  ab mouse move ${=xy} >/dev/null
  sleep 0.2
}
# 挪过去但不滚页面：菜单、提示条、确认框开着时用（页面一滚菜单就关）
mouse_at() {
  local xy
  xy=$(ab eval "$P.at($1)")
  xy=${xy//\"/}
  ab mouse move ${=xy} >/dev/null
  sleep 0.2
}
# 按下、松开一回交给浏览器：原来一下一条命令，零件页点几十下，光开命令就十几秒
click() { ab batch --bail "mouse down" "mouse up" >/dev/null; }
right_click() { ab mouse down right >/dev/null; ab mouse up right >/dev/null; }
# 关掉的菜单淡出画完、从页面上拿掉
menus_gone() { ab wait --fn "document.querySelectorAll('.menu').length === 0" >/dev/null 2>&1 || true; }
# 取某一点的坐标，先不挪鼠标（两步要连着挪、中间不能停的时候用）
point() { local xy; xy=$(ab eval "$P.at($1)"); print -r -- ${xy//\"/}; }
