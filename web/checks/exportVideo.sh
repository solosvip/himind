# 网页检查：导出一个视频的一档（下载与导出第 04 张；browserCheck.sh 拼进来跑，接在 exportImage.sh 后面，用 detailMenu.sh 的 $D、
# videoDownload.sh 的 $V、imageViewer.sh 的 $P）。视频上右键、播放器「⋯」里「下载视频」下面是「导出视频 ▸」，下一级是各档、各写多大、不打勾；
# 挑一档就照导出放哪叫后台导（名字照这条推文起「@账号 发布日期」），侧栏底下的任务条写「正在导出视频」、能取消；
# 导完右下角照导出一张图那样说导到哪、叫什么，「在访达中显示」选中它；没导成说原因。假外框照后台的样子导（fakeExport.ts）。每个 ✓ 后面写着它防什么问题。
ab eval "window.__ev = (() => {
  const S = window.__shell, X = () => window.__fakeShell.settings.exports;
  const task = () => S.\$('.sb-task-row[data-task=export]')?.textContent ?? '';
  return { X, task };
})(); true" >/dev/null
EV=window.__ev
# 单独编一条带视频的（存好的是 720p，能放）：前面几串在别的那条上另下过一档，那个视频换成了浏览器里放不了的本机地址
ab eval "(() => { const f = window.__fakeShell;
  const id = f.add({ authorHandle: 'video_out', lead: '一个视频', wire: { published_at: '2026-10-22T08:00:00.000Z' } });
  const it = f.items.find((one) => one.id === id);
  f.setDetail(id, { id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@video_out/内容.md',
    root: { id: '1', url: it.url, author_handle: it.author_handle, author_name: it.author_name, text: '一个视频', published_at: '2026-10-22T08:00:00.000Z',
      quote: [], media: [{ kind: 'video', width: 1280, height: 720, src: $P.pic(1280, 720, '#a65b7f'), state: 'done',
        link: 'https://x.com/video_out/status/1/video/1',
        video: { file: '2.mp4', state: 'done', lines: 720, src: $V.webm, qualities: $V.qualities } }] },
    thread: [], comments: [] });
  window.__evId = id; return true; })()" >/dev/null
ab eval "$P.openRow(window.__evId); true" >/dev/null
expect "打开那一条：视频画出来了，没开着菜单、没在导（检查自己的准备）" "!!$D.video() && $D.menus().length === 0 && $EV.X().state.phase !== 'running'"

# —— 视频上右键：「下载视频」下面是「导出视频」，下一级各档、各写多大、不打勾
check "在视频上点右键（检查自己的准备）" "$D.right($D.video())"
expect "视频上：下载视频、导出视频、删除已下载的视频（防：视频只能下进资料库，导不出来）" \
  "JSON.stringify($D.top().slice(0, 4)) === JSON.stringify(['下载视频', '导出视频', '删除已下载的视频', '—'])"
ab eval "$D.pick('导出视频'); true" >/dev/null
expect "「导出视频」下一级：各档、每档约多大，估不出的写明，哪档都不打勾（防：看着像在选「现在放哪档」）" \
  "JSON.stringify($V.menu(1)) === JSON.stringify([['360p', '约 1 MB', null], ['720p', '约 17 MB', null], ['1080p', '大小未知', null]])"
ab eval "window.__ev0 = $EV.X().started.length; $V.pick('1080p', 1); true" >/dev/null
expect "挑 1080p：照导出放哪叫后台导这个视频的这一档，名字照这条推文起（防：导成别的档，名字是乱码或者别人的）" \
  "$EV.X().started.length === window.__ev0 + 1 && JSON.stringify($EV.X().started.at(-1)) === JSON.stringify({ ids: [window.__evId], format: 'video', \
  folder: '/Users/me/Downloads', video: { file: '2.mp4', lines: 1080, name: '@video_out 2026-10-22' } })"
expect "导完：右下角说导到「下载」、导成什么名字，带「在访达中显示」（防：导完不知道放哪了）" \
  "$P.last() === '已导出到「下载」：@video_out 2026-10-22.mp4' && !!$P.toastAction('在访达中显示')"
ab eval "$P.toastAction('在访达中显示').click(); true" >/dev/null
expect "点「在访达中显示」：选中导好的那个视频" "$EV.X().revealed.at(-1) === '/Users/me/Downloads/@video_out 2026-10-22.mp4'"

# —— 播放器「⋯」里也有，在「下载视频」下面；导着的时候任务条写「正在导出视频」，能取消
ab eval "$V.button(0).click(); true" >/dev/null
expect "播放器「⋯」里：「下载视频」下面是「导出视频」（防：只有右键里找得到）" \
  "(() => { const n = $V.menu().map((one) => one[0]); return n.indexOf('导出视频') === n.indexOf('下载视频') + 1; })()"
ab eval "$pace.hold('export'); $V.pick('导出视频'); true" >/dev/null
expect "下一级开着（检查自己的准备）" "$V.menu(1).length === 3"
ab eval "$V.pick('720p', 1); true" >/dev/null
expect "导着的时候侧栏底下写「正在导出视频」（防：大视频导半天没有一点动静）" "$EV.task() === '正在导出视频' && $EV.X().started.at(-1).video.lines === 720"
ab eval "$S.\$('.sb-task').click(); true" >/dev/null
expect "点任务条：下面是「取消导出」" "$D.top().includes('取消导出')"
ab eval "$D.pick('取消导出'); true" >/dev/null
expect "取消：后台停下，说「已取消导出」，任务条没了（防：取消了还在后台接着下）" "$EV.X().state.phase === 'cancelled' && $P.last() === '已取消导出' && $EV.task() === ''"

# —— 没导成：说原因
ab eval "$pace.release('export'); $EV.X().videoFailure = '原视频已不可访问'; true" >/dev/null
check "又在视频上点右键（检查自己的准备）" "$D.right($D.video())"
ab eval "$D.pick('导出视频'); true" >/dev/null
expect "下一级开着（检查自己的准备）" "$V.menu(1).length === 3"
ab eval "$V.pick('360p', 1); true" >/dev/null
expect "X 那边没有了：右下角说「导出失败：原视频已不可访问」，没有按钮（防：点了没反应，以为导出了）" \
  "(() => { const t = [...document.querySelectorAll('.toast:not([data-leaving])')].at(-1);
    return t?.querySelector('.toast-message')?.textContent === '导出失败：原视频已不可访问' && !t.querySelector('.toast-action'); })()"
ab eval "$EV.X().videoFailure = null; true" >/dev/null
expect "菜单都关了（检查自己的准备：后面的检查照没开菜单看）" "$D.menus().length === 0"
no_page_errors "导出一个视频"
