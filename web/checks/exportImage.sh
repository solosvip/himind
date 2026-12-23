# 网页检查：导出一张图照设置里的导出放哪走（下载与导出「导出放哪」；browserCheck.sh 拼进来跑，接在 detailMenu.sh 后面，用它开着的那条、$D 和 imageViewer.sh 的 $P）。
# 每次询问：先弹面板（从上回选的打开），存进选的文件夹、提示条写文件夹名，选的记下来；点了取消什么都不导。
# 直接存进定好的文件夹：不弹面板；定好的找不到了（移动硬盘拔了）退回「下载」并说一声。每个 ✓ 后面写着它防什么问题。
ab eval "window.__ei = (() => {
  const F = () => window.__fakeShell, X = () => F().settings.exports;
  // 改设置里的导出放哪：后台记着的换掉，再说一声后台在（网页照它重读，和后台重开时一样）
  const place = (ask, folder) => { F().settings.exportAsk = ask; F().settings.exportFolder = folder; F().setOnline(true); };
  const saved = () => F().saves.saved;
  return { X, place, saved };
})(); true" >/dev/null
E=window.__ei
# 在图上点右键、点「导出图片」，等下一级开着
export_menu() {
  ab eval "$D.right($D.image()); true" >/dev/null
  expect "图上的菜单开着（检查自己的准备）" "$D.top()[0] === '查看大图' && $D.top().includes('导出图片')"
  ab eval "$D.pick('导出图片'); true" >/dev/null
  expect "「导出图片」下一级开着（检查自己的准备）" "$D.sub().length === 2"
}
expect "详情里开着那一条，图在（检查自己的准备）" "!!$D.image() && $D.menus().length === 0"

# —— 每次询问
ab eval "$E.place(true, ''); $E.X().pick = '/Users/me/Desktop/图'; window.__ei0 = $E.X().panels.length; true" >/dev/null
export_menu
expect "每次询问时「导出图片」下一级照旧 WebP、PNG，字不带省略号" "JSON.stringify($D.sub()) === JSON.stringify(['WebP', 'PNG'])"
ab eval "$D.pick('PNG', 1); true" >/dev/null
expect "挑 PNG：先弹面板，从「下载」打开；存进选的文件夹，提示条写那个文件夹的名字（防：存完不知道存哪了）" \
  "$E.X().panels.length === window.__ei0 + 1 && JSON.stringify($E.X().panels.at(-1)) === JSON.stringify({ purpose: 'files', from: '/Users/me/Downloads' }) && \
  $E.saved().at(-1) === '/Users/me/Desktop/图/@menu_fan 2026-10-22.png' && $P.last() === '已导出到「图」：@menu_fan 2026-10-22.png'"
ab eval "$P.toastAction('在访达中显示').click(); true" >/dev/null
expect "点这条的「在访达中显示」：选中存进那个文件夹的那张（防：在访达里打开的是「下载」）" "window.__fakeShell.saves.revealed.at(-1) === '/Users/me/Desktop/图/@menu_fan 2026-10-22.png'"
expect "选的文件夹记进设置（防：下回面板又从「下载」打开）" "window.__fakeShell.settings.exportFolder === '/Users/me/Desktop/图' && window.__fakeShell.settings.exportAsk"

export_menu
# 从点之前就盯着新冒出来的提示条（只看有没有新的：旧的那条到点自己消失不算，机器忙时等得久会碰上）
ab eval "$E.X().pick = null; window.__eiSaved = $E.saved().length; window.__eiNew = []; window.__eiOld = new Set($P.toasts());
  window.__eiWatch = new MutationObserver(() => $P.toasts().forEach((one) => \
    window.__eiOld.has(one) || window.__eiNew.includes(one) || window.__eiNew.push(one)));
  window.__eiWatch.observe(document.body, { childList: true, subtree: true, characterData: true }); $D.pick('WebP', 1); true" >/dev/null
expect "面板从上回选的那个打开" "$E.X().panels.at(-1).from === '/Users/me/Desktop/图'"
check "面板里点了取消：不导、不出新的提示条（防：点了取消还导到别处）" "$E.saved().length === window.__eiSaved && window.__eiNew.length === 0 && $D.menus().length === 0"
ab eval "window.__eiWatch.disconnect(); true" >/dev/null

# —— 直接存进定好的文件夹
ab eval "$E.place(false, '/Users/me/Desktop/图'); window.__ei0 = $E.X().panels.length; true" >/dev/null
export_menu
ab eval "$D.pick('WebP', 1); true" >/dev/null
expect "挑 WebP：不弹面板，直接存进那个文件夹（防：定好了文件夹还每回都问）" \
  "$E.X().panels.length === window.__ei0 && $E.saved().at(-1) === '/Users/me/Desktop/图/@menu_fan 2026-10-22.webp' && \
  $P.last() === '已导出到「图」：@menu_fan 2026-10-22.webp'"

# —— 定好的找不到了：退回「下载」，说一声；设置里的不动
ab eval "$E.place(false, '/Volumes/T7/图'); $E.X().gone = ['/Volumes/T7/图']; true" >/dev/null
export_menu
ab eval "$D.pick('PNG', 1); true" >/dev/null
expect "找不到：存进「下载」（重名加「 2」），提示条说找不到哪个、改到哪了（防：导不出来，或者悄悄存到别处找不着）" \
  "$E.saved().at(-1) === '/Users/me/Downloads/@menu_fan 2026-10-22 2.png' && $P.last() === '找不到「图」文件夹，已改为导出到「下载」：@menu_fan 2026-10-22 2.png'"
check "设置里记着的还是那个文件夹（防：退回一次就把设置冲掉，插回硬盘也不导进去了）" "window.__fakeShell.settings.exportFolder === '/Volumes/T7/图'"
ab eval "$E.X().gone = []; $E.place(false, ''); $D.esc(); true" >/dev/null
expect "放回默认的「下载」（检查自己的准备：后面的检查照「下载」看）" "$D.menus().length === 0 && window.__fakeShell.settings.exportFolder === ''"
no_page_errors "导出一张图到哪"
