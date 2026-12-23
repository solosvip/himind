# 网页检查：导出 YouTube 视频（YouTube这条线第 09 张；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S）。
# YouTube 的视频不下进资料库，导出时用 YouTube 工具现下：右键「导出 ▸」第一项写「视频」，没有「下载」「删除已下载的」；
# YouTube 工具没下好时先问一句（和转写时问的一样，按钮写「下载并导出」），取消什么都不导；答应了带上 tools 开始，
# 侧栏底下的任务条写下到几成（先下工具、再下视频），点开那一行写在下什么。假外框照后台的样子回（fakeMediaFiles.ts、fakeExport.ts）。
# 挑几 p（第 10 张）：「视频」有下一级，列到这条最高那档；1440p、2160p 写「要转格式」，这台 Mac 不能转（后台说 converter 是 false）不列；
# 挑哪档叫后台导哪档（lines），转格式时点开任务条写「转换视频格式」。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__ey = (() => {
  const S = window.__shell, F = () => window.__fakeShell, X = () => F().settings.exports;
  const rowOf = (id) => S.$('.list-pane [data-item-id="' + id + '"]');
  const menus = () => S.$$('.menu:not([data-leaving])');
  const names = (menu) => [...(menu?.querySelectorAll('.menu-item .menu-name') ?? [])].map((one) => one.textContent);
  const top = () => names(menus()[0]);
  const sub = () => names(menus()[1]);
  const third = () => names(menus()[2]);
  const values = () => [...(menus()[2]?.querySelectorAll('.menu-item') ?? [])].map((one) => one.querySelector('.menu-value')?.textContent ?? '');
  const pick = (label, level = 0) =>
    [...(menus()[level]?.querySelectorAll('.menu-item') ?? [])].find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const rightClick = (id) => {
    const r = rowOf(id).getBoundingClientRect();
    rowOf(id).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 }));
  };
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true }));
  const dialog = () => document.querySelector('.confirm-backdrop:not([data-leaving]) .confirm');
  const task = () => S.$('.sb-task-row[data-task=export]')?.textContent ?? '';
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  // 照后台的样子加一条 YouTube 视频（和 youtubeVideo.sh 一样）：列表那一行的配图是封面（算视频），视频本身不下
  const cover = F().picture(97, 1280, 720);
  const id = F().add({ authorHandle: 'made_up_channel', lead: 'Small models for notes', wire: {
    source: 'youtube', url: 'https://www.youtube.com/watch?v=fakeVid0001', author_id: 'UCfakechannel0000000001', author_name: 'Made Up Channel',
    duration: '12:34', stats: { likes: 678, replies: 2, reposts: null, views: 12345 }, media: [{ kind: 'video', width: 1280, height: 720, thumb: cover }] } });
  window.__eyId = id;
  // 一条 4K 的（挑 2K、4K 那两档）
  window.__eySharp = F().add({ authorHandle: 'made_up_channel', lead: 'Walking through Tokyo in 4K', wire: {
    source: 'youtube', url: 'https://www.youtube.com/watch?v=fakeVid0004', author_id: 'UCfakechannel0000000001', author_name: 'Made Up Channel',
    duration: '41:02', stats: { likes: 9, replies: 0, reposts: null, views: 321 },
    media: [{ kind: 'video', width: 3840, height: 2160, thumb: F().picture(98, 1280, 720) }] } });
  return { X, rowOf, menus, top, sub, third, values, pick, rightClick, esc, dialog, task, toasts };
})();
true
JS
)" >/dev/null
Y=window.__ey
# 侧栏照后台回的各来源条数列来源，条数是开页以后另外问回来的：先等它露出来再点（和 youtubeVideo.sh 一样）
expect "侧栏里有 YouTube 那一行（检查自己的准备）" "!!$S.\$('.sb-nav [data-source=\"youtube\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"youtube\"]').click()" >/dev/null
expect "YouTube 那一条画出来了（检查自己的准备）" "!!$Y.rowOf(window.__eyId)"

# —— 右键：没有下载、删除，「导出 ▸」第一项是「视频」
ab eval "$Y.rightClick(window.__eyId); true" >/dev/null
expect "右键 YouTube 视频：没有「下载全部视频」「删除已下载的」（防：视频不下进资料库，点了也下不了）" \
  "$Y.top().includes('导出') && !$Y.top().some((one) => /^(下载|删除|正在下载)/.test(one))"
ab eval "$Y.pick('导出'); true" >/dev/null
expect "「导出 ▸」第一项写「视频」，后面 MD 文档、HTML 网页（防：YouTube 视频导不出来，只有 MD、HTML）" \
  "JSON.stringify($Y.sub()) === JSON.stringify(['视频', 'MD 文档', 'HTML 网页'])"

# —— 挑几 p：这条最高 720p，只列到 720p
ab eval "$Y.pick('视频', 1); true" >/dev/null
expect "「视频 ▸」下一级列这条有的几档，最高 720p 就从 720p 列起（防：列了下不到的 1080p，导出来其实还是 720p）" \
  "JSON.stringify($Y.third()) === JSON.stringify(['720p', '480p', '360p']) && $Y.values().every((one) => one === '')"

# —— 工具没下好：先问一句，取消什么都不导
ab eval "$Y.X().askTools = true; $Y.X().held = true; $Y.pick('720p', 2); true" >/dev/null
expect "点「视频」：工具没下好先问「先下载 YouTube 工具？」，写多大、按钮「下载并导出」（防：不问就下 80 MB 的工具）" \
  "$Y.dialog()?.dataset.tone === 'choice' && $Y.dialog().querySelector('.confirm-title')?.textContent === '先下载 YouTube 工具？' \
   && /约 80 MB/.test($Y.dialog().textContent) && $Y.dialog().querySelector('[data-answer=yes]')?.textContent === '下载并导出' \
   && $Y.dialog().querySelector('.confirm-detail')?.textContent === '导出 YouTube 视频前需下载 YouTube 工具。只需下载一次，之后 himind 会自动更新。'"
ab eval "$Y.dialog().querySelector('[data-answer=no]').click(); true" >/dev/null
expect "点取消：不导、不出提示条、侧栏底下没有在导出（防：取消了还是下了工具、或者报一句导出失败）" \
  "!$Y.dialog() && $Y.X().started.length === 0 && $Y.toasts().length === 0 && $Y.task() === ''"

# —— 答应了：带上 tools 开始，任务条写下到几成
ab eval "$Y.rightClick(window.__eyId); true" >/dev/null
expect "菜单开着（检查自己的准备）" "$Y.top().includes('导出')"
ab eval "$Y.pick('导出'); true" >/dev/null
expect "下一级开着（检查自己的准备）" "$Y.sub()[0] === '视频'"
ab eval "$Y.pick('视频', 1); true" >/dev/null
expect "第三级开着（检查自己的准备）" "$Y.third()[0] === '720p'"
ab eval "$Y.X().downloading = { what: 'tools', progress: 0.2 }; $Y.pick('720p', 2); true" >/dev/null
expect "又问一回（取消过不算答应）" "$Y.dialog()?.querySelector('.confirm-title')?.textContent === '先下载 YouTube 工具？'"
ab eval "$Y.dialog().querySelector('[data-answer=yes]').click(); true" >/dev/null
expect "点「下载并导出」：叫后台导这一条的视频、带上答应了先下工具和挑的 720p（防：答应了也不带，后台一直问；挑了 720p 导出 1080p）" \
  "JSON.stringify($Y.X().started) === JSON.stringify([{ ids: [window.__eyId], format: 'media', folder: '/Users/me/Downloads', tools: true, lines: 720 }])"
expect "先下工具时任务条写「正在导出 · 20%」（防：下工具、下视频要好几分钟，看不出动静）" "$Y.task() === '正在导出 · 20%'"
ab eval "$Y.X().downloading = { what: 'video', progress: 0.354 }; true" >/dev/null
expect "下视频时跟着走，几成照整数写" "$Y.task() === '正在导出 · 35%'"
ab eval "$S.\$('.sb-task').click(); true" >/dev/null
expect "点任务条：小标题写在下什么（防：只看到百分比，不知道在下工具还是视频）" \
  "$S.\$('.menu:not([data-leaving]) .menu-head')?.textContent === '正在导出 · 下载 YouTube 视频' && $Y.top().includes('取消导出')"
ab eval "$Y.esc(); $Y.X().held = false; true" >/dev/null
expect "导完：任务条没了，右下角说导到哪了" "$Y.task() === '' && $Y.toasts().at(-1) === '已导出到「下载」：收藏 ' + window.__eyId"

# —— 4K 的：列 2160p、1440p，右边写「要转格式」；转格式时任务条写在转
ab eval "$Y.rightClick(window.__eySharp); true" >/dev/null
expect "右键 4K 的那条（检查自己的准备）" "$Y.top().includes('导出')"
ab eval "$Y.pick('导出'); true" >/dev/null
ab eval "$Y.pick('视频', 1); true" >/dev/null
expect "4K 的从 2160p 列起，2K、4K 右边写「要转格式」（防：不说一声，用户不知道这两档要多等好一阵）" \
  "JSON.stringify($Y.third()) === JSON.stringify(['2160p（4K）', '1440p（2K）', '1080p', '720p', '480p', '360p']) \
   && JSON.stringify($Y.values()) === JSON.stringify(['要转格式', '要转格式', '', '', '', ''])"
ab eval "$Y.X().held = true; $Y.X().downloading = { what: 'convert', progress: 0.5 }; $Y.pick('2160p（4K）', 2); true" >/dev/null
expect "挑 2160p：叫后台导 2160p（防：挑了 4K 还照 1080p 导）" \
  "$Y.X().started.at(-1)?.lines === 2160 && $Y.X().started.at(-1)?.ids[0] === window.__eySharp"
expect "转格式时任务条照样写几成" "$Y.task() === '正在导出 · 50%'"
ab eval "$S.\$('.sb-task').click(); true" >/dev/null
expect "点任务条：写在「转换视频格式」（防：下完了还在等，看起来像卡住）" \
  "$S.\$('.menu:not([data-leaving]) .menu-head')?.textContent === '正在导出 · 转换视频格式'"
ab eval "$Y.esc(); $Y.X().downloading = null; $Y.X().held = false; true" >/dev/null
expect "导完任务条没了（检查自己的准备）" "$Y.task() === ''"

# —— 这台 Mac 不能转格式：不列 2K、4K
ab eval "window.__fakeShell.mediaFiles.converter = false; $Y.rightClick(window.__eySharp); true" >/dev/null
expect "右键 4K 的那条（检查自己的准备）" "$Y.top().includes('导出')"
ab eval "$Y.pick('导出'); true" >/dev/null
ab eval "$Y.pick('视频', 1); true" >/dev/null
expect "找不到 ffmpeg：从 1080p 列起（防：列了 4K，点了下半天才说转不了）" \
  "JSON.stringify($Y.third()) === JSON.stringify(['1080p', '720p', '480p', '360p'])"
ab eval "$Y.esc(); $Y.esc(); $Y.esc(); window.__fakeShell.mediaFiles.converter = true; true" >/dev/null

# —— 详情右上角「更多」：和右键是同一个菜单，「导出 ▸ 视频 ▸」照样挑几 p。YouTube 放的是官方播放器，视频上加不了「⋯」，
# 详情里导出就在右上角这里（2026-12-19 用户验收第 10 张时在详情里没找到，看过右上角说这里有就可以）
ab eval "$Y.rowOf(window.__eySharp).click(); true" >/dev/null
expect "点开 4K 那条，详情右上角有「更多」（检查自己的准备）" \
  "$S.\$('.detail-pane')?.textContent.includes('Walking through Tokyo in 4K') && !!$S.\$('.detail-pane [aria-label=\"更多\"]')"
ab eval "$S.\$('.detail-pane [aria-label=\"更多\"]').click(); true" >/dev/null
expect "详情右上角「更多」里有「导出」，没有下载、删除（防：只有列表右键导得出，详情里找不到）" \
  "$Y.top().includes('导出') && !$Y.top().some((one) => /^(下载|删除|正在下载)/.test(one))"
ab eval "$Y.pick('导出'); true" >/dev/null
ab eval "$Y.pick('视频', 1); true" >/dev/null
expect "详情「更多 ▸ 导出 ▸ 视频 ▸」和右键一样从 2160p 列起（防：详情里只能导一档 1080p）" \
  "JSON.stringify($Y.third()) === JSON.stringify(['2160p（4K）', '1440p（2K）', '1080p', '720p', '480p', '360p'])"
ab eval "$Y.esc(); $Y.esc(); $Y.esc(); true" >/dev/null
