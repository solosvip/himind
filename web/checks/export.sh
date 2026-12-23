# 网页检查：导出整条收藏（媒体下载第 04 张；browserCheck.sh 拼进来跑，接在 copyPath.sh 后面，用 browserCheck.sh 里的 open_shell 和 $S）。
# 三处菜单（列表右键、详情工具栏的「更多」、多选工具栏的「更多」）都有「导出」，下一级是图片和视频（照有哪几样写）/ MD 文档 / HTML 网页；
# 导到哪照设置（下载与导出「导出放哪」）：默认直接导进「下载」、不弹面板；选了每次询问的，先弹面板（从上回选的打开），
# 点了取消什么都不做，选了的记下来；设置里的文件夹找不到了退回「下载」并说一声。导完右下角说导到哪了（「已导出到「下载」：那一条的文件夹」，有拿不到的说几个），能点开导出的文件夹；
# 几条一起导时侧栏底下的任务条写进度，点开能取消，取消了说导好的几条留着。假外框照后台的样子导（fakeExport.ts）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__ex = (() => {
  const S = window.__shell, F = () => window.__fakeShell, X = () => F().settings.exports;
  const ids = () => S.rows().map((row) => Number(row.dataset.itemId));
  const rowOf = (id) => S.$('.item-row[data-item-id="' + id + '"]');
  const menus = () => S.$$('.menu:not([data-leaving])');
  const names = (menu) => [...(menu?.querySelectorAll('.menu-item .menu-name') ?? [])].map((one) => one.textContent);
  const top = () => names(menus()[0]);
  const sub = () => names(menus()[1]);
  const pick = (label, level = 0) => [...(menus()[level]?.querySelectorAll('.menu-item') ?? [])].find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const rightClick = (id) => { const r = rowOf(id).getBoundingClientRect(); rowOf(id).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 })); };
  const click = (id, mods = {}) => rowOf(id).dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, ...mods }));
  const more = (where) => S.$$(where + ' .tb-right .cap-button').find((one) => one.getAttribute('aria-label') === '更多')?.click();
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  const last = () => toasts().at(-1) ?? '';
  const act = (label) => S.$$('.toast:not([data-leaving]) .toast-action').filter((one) => one.textContent === label).at(-1);
  const panels = () => X().panels.length;
  // 改设置里的导出放哪：后台记着的换掉，再说一声后台在（网页照它重读，和后台重开时一样）
  const place = (ask, folder) => { F().settings.exportAsk = ask; F().settings.exportFolder = folder; F().setOnline(true); };
  const task = () => S.$('.sb-task-row[data-task=export]')?.textContent ?? '';
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));
  return { X, ids, rowOf, menus, top, sub, pick, rightClick, click, more, toasts, last, act, panels, place, task, esc };
})();
JS
)" >/dev/null
E=window.__ex
# 开菜单（$1 是开它的那句），等它画出来再点「导出」（$2 是它的名字），等下一级开着
export_menu() {
  ab eval "$1; true" >/dev/null
  expect "菜单开着（检查自己的准备）" "$E.top().includes('$2')"
  ab eval "$E.pick('$2'); true" >/dev/null
  expect "下一级开着（检查自己的准备）" "$E.sub().length >= 2"
}
expect "外壳画出来了（检查自己的准备）" "$S.rows().length >= 4"
ab eval "window.__e0 = $E.ids()[0]; window.__e1 = $E.ids()[1]; window.__e2 = $E.ids()[2]; window.__e3 = $E.ids()[3]; true" >/dev/null

# —— 列表右键：「导出」在「复制路径给 AI」下面，下一级三样
ab eval "$E.rightClick(window.__e1); true" >/dev/null
expect "右键一条：「导出」跟在「复制路径给 AI」和下载那一两项后面（防：导出藏在别处找不到）" \
  "(() => { const n = $E.top(); const at = n.indexOf('导出'); return at > 0 && n.slice(0, at).filter((x) => !/^(下载|删除|正在下载)/.test(x)).at(-1) === '复制路径给 AI'; })()"
ab eval "$E.pick('导出'); true" >/dev/null
expect "点「导出」开下一级：图片和视频（照这一条有哪几样写）、MD 文档、HTML 网页" \
  "['图片', '视频', '图片和视频'].includes($E.sub()[0]) && JSON.stringify($E.sub().slice(1)) === JSON.stringify(['MD 文档', 'HTML 网页'])"

# —— 导一条：设置里是默认的「下载」、不问，不弹面板直接导进去；导完说一声、能打开它
ab eval "$pace.hold('export'); $E.pick('MD 文档', 1); true" >/dev/null
expect "点了一样：不弹面板，叫后台导这一条、导成 MD、导进「下载」（防：每回都弹面板问一遍）" \
  "$E.panels() === 0 && JSON.stringify($E.X().started) === JSON.stringify([{ ids: [window.__e1], format: 'markdown', folder: '/Users/me/Downloads' }])"
expect "导一条时侧栏底下写「正在导出」（防：大视频导半天没有一点动静）" "$E.task() === '正在导出'"
ab eval "$pace.release('export')" >/dev/null
expect "导完：右下角说导进「下载」的哪个文件夹，带「打开文件夹」；侧栏底下那行没了（防：只说「导出完成」，在「下载」里找不到，待定第 183 张）" \
  "$E.last() === '已导出到「下载」：收藏 ' + window.__e1 && !!$E.act('打开文件夹') && $E.task() === ''"
ab eval "$E.act('打开文件夹').click(); true" >/dev/null
expect "点「打开文件夹」：在访达里显示导好的那一条的文件夹（防：只开到「下载」，还得自己找）" "JSON.stringify($E.X().revealed) === JSON.stringify(['/Users/me/Downloads/收藏 ' + window.__e1])"

# —— 设置里选了每次询问：点了先弹面板；面板里点了取消什么都不做
ab eval "$E.place(true, ''); true" >/dev/null
export_menu "$E.rightClick(window.__e1)" 导出
expect "每次询问时下一级照旧三样，字不带省略号" "JSON.stringify($E.sub().slice(1)) === JSON.stringify(['MD 文档', 'HTML 网页'])"
ab eval "$E.X().pick = null; window.__t0 = $E.toasts().length; $E.pick('MD 文档', 1); true" >/dev/null
expect "点了一样：先叫外框弹面板选导出到哪，从「下载」打开（防：不问放哪就导到别处去了）" \
  "$E.panels() === 1 && JSON.stringify($E.X().panels[0]) === JSON.stringify({ purpose: 'items', from: '/Users/me/Downloads' })"
check "面板里点了取消：不开始导、不出提示条（防：点了取消还导、还报错）" "$E.X().started.length === 1 && $E.toasts().length === window.__t0 && !$E.menus().length"
ab eval "$E.X().pick = '/Users/me/Desktop/导出'; true" >/dev/null

# —— 详情工具栏的「更多」：有拿不到的说几个
ab eval "$E.click(window.__e2); true" >/dev/null
expect "打开了第三条（检查自己的准备）" "!!$S.\$('.detail-pane .detail-body:not(.detail-ghost) .tweet-detail')"
ab eval "$E.X().missingEach = 2; $E.more('.detail-pane'); true" >/dev/null
expect "详情工具栏的「更多」：也有「导出」" "$E.top().includes('导出')"
export_menu "0" 导出
ab eval "$E.pick('HTML 网页', 1); true" >/dev/null
expect "面板里选了文件夹：导成 HTML 导进那里，导完说导进了它、「2 个文件无法获取」（防：图没拿到也说全好了，打开才发现缺图）" \
  "$E.X().started.at(-1).format === 'html' && $E.X().started.at(-1).folder === '/Users/me/Desktop/导出'
   && $E.last() === '已导出到「导出」：收藏 ' + window.__e2 + '，2 个文件无法获取'"
expect "选的文件夹记进设置（防：下回面板又从「下载」打开，还得再找一遍）" "window.__fakeShell.settings.exportFolder === '/Users/me/Desktop/导出' && window.__fakeShell.settings.exportAsk"
ab eval "$E.X().missingEach = 0; true" >/dev/null

# —— 多选的「更多」：几条一起导，任务条写进度、能取消
ab eval "$E.esc(); $E.click(window.__e0, { metaKey: true }); setTimeout(() => $E.click(window.__e3, { metaKey: true }), 120); true" >/dev/null
expect "⌘ 点选了几条（检查自己的准备）" "$S.title().startsWith('已选 ')"
ab eval "window.__n = Number($S.title().match(/\\d+/)[0]); $pace.hold('export'); $E.more('.list-pane'); true" >/dev/null
expect "多选工具栏的「更多」：写「导出 N 条」" "$E.top().includes('导出 ' + window.__n + ' 条')"
export_menu "0" "导出 $(ab eval 'window.__n') 条"
ab eval "$E.pick($E.sub()[0], 1); true" >/dev/null
expect "几条一起导：面板从上回选的那个文件夹打开，叫后台照选的这几条导、只要媒体" \
  "(() => { const s = $E.X().started.at(-1); \
  return $E.X().panels.at(-1).from === '/Users/me/Desktop/导出' && s.format === 'media' && s.ids.length === window.__n; })()"
expect "侧栏底下的任务条写「正在导出 0/N 条」（防：几条一起导时看不出导到哪了）" "$E.task() === '正在导出 0/' + window.__n + ' 条'"
ab eval "$pace.step('export')" >/dev/null
expect "导好一条：任务条跟着走" "$E.task() === '正在导出 1/' + window.__n + ' 条'"
ab eval "$S.\$('.sb-task').click(); true" >/dev/null
expect "点任务条：小标题写导到哪了，下面是「取消导出」" "$S.\$('.menu:not([data-leaving]) .menu-head')?.textContent === '正在导出 1/' + window.__n + ' 条' && $E.top().includes('取消导出')"
ab eval "$E.pick('取消导出'); true" >/dev/null
expect "取消：后台停下，说「已取消导出，已导出的 1 条保留」，任务条没了（防：取消了还在后台接着下）" "$E.X().state.phase === 'cancelled' && $E.last() === '已取消导出，已导出的 1 条保留' && $E.task() === ''"
ab eval "$E.act('打开文件夹').click(); true" >/dev/null
expect "几条时「打开文件夹」开的是选的那个文件夹" "$E.X().revealed.at(-1) === '/Users/me/Desktop/导出'"

# —— 后台不收：说为什么
ab eval "$pace.release('export'); $E.X().reject = '导出文件夹不存在：/Volumes/T7'; true" >/dev/null
export_menu "$E.rightClick(window.__e1)" 导出
ab eval "$E.pick('MD 文档', 1); true" >/dev/null
expect "后台不收（文件夹不在了）：提示条写原话（防：点了没反应，不知道为什么）" "$E.last() === '导出失败：导出文件夹不存在：/Volumes/T7'"
ab eval "$E.X().reject = null; $E.esc(); true" >/dev/null

# —— 设置里定的文件夹找不到了（移动硬盘拔了）：退回「下载」，说一声；设置里的不动（插回来照旧导进去）
ab eval "$E.place(false, '/Volumes/T7/导出'); $E.X().gone = ['/Volumes/T7/导出']; window.__p1 = $E.panels(); window.__exSeen = [];
  window.__exWatch = new MutationObserver(() => $E.toasts().forEach((one) => window.__exSeen.includes(one) || window.__exSeen.push(one)));
  window.__exWatch.observe(document.body, { childList: true, subtree: true, characterData: true }); true" >/dev/null
export_menu "$E.rightClick(window.__e1)" 导出
ab eval "$E.pick('MD 文档', 1); true" >/dev/null
expect "找不到：不弹面板，导进「下载」，提示条说找不到哪个、改到哪了（防：导不出来，或者悄悄导到别处找不着）" \
  "$E.panels() === window.__p1 && $E.X().started.at(-1).folder === '/Users/me/Downloads' && window.__exSeen.includes('找不到「导出」文件夹，已改为导出到「下载」')"
expect "设置里记着的还是那个文件夹（防：退回一次就把设置冲掉了）" "window.__fakeShell.settings.exportFolder === '/Volumes/T7/导出' && !window.__fakeShell.settings.exportAsk"
expect "导完说导进了「下载」（找不到哪个开始时说过了，不再说一遍）" "window.__exSeen.at(-1) === '已导出到「下载」：收藏 ' + window.__e1 && \
  window.__exSeen.filter((one) => one.startsWith('找不到')).length === 1"
ab eval "window.__exWatch.disconnect(); $E.X().gone = []; $E.place(false, ''); $E.esc(); true" >/dev/null
no_page_errors "导出"
