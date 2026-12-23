# 网页检查：一张图、一个视频的单独下载和删除（下载与导出第 03 张；browserCheck.sh 拼进来跑，接在 detailMenu.sh 后面，
# 用 imageViewer.sh 的 $P、videoDownload.sh 的 $V、detailMenu.sh 的 $D 和 $S）。
# 图上右键：没下的「下载图片」，下好的「删除已下载的图片」；看大图右上角「下载」「导出」两颗，下好的那颗是勾、点了出「删除已下载的图片」，
# 删了能撤销、撤了勾回来；删了以后导出改从原网站取；翻图时按钮照那一张的样子、不闪上一张的；没下成说「图片下载失败」带「重试」。
# 视频：右键和播放器「⋯」里，存好了的多「删除已下载的视频」，删了换成原网站那档。假外框照后台的样子回（fakeMediaFiles.ts）。每个 ✓ 后面写着它防什么问题。
ab eval "(() => { const f = window.__fakeShell;
  const id = f.add({ authorHandle: 'file_fan', lead: '两张图、一个视频', wire: { published_at: '2026-10-22T08:00:00.000Z' } });
  const it = f.items.find((one) => one.id === id);
  f.setDetail(id, { id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@file_fan/内容.md',
    root: { id: '1', url: it.url, author_handle: it.author_handle, author_name: it.author_name, text: '下好的一张、没下的一张、存好的一个视频',
      published_at: '2026-10-22T08:00:00.000Z', quote: [], media: [
      { kind: 'image', width: 1600, height: 900, src: $P.pic(1600, 900, '#5b7fa6'), state: 'done', link: null, file: '1.webp' },
      { kind: 'image', width: 1200, height: 800, src: $P.pic(1200, 800, '#7fa65b'), state: 'remote', link: null, file: '2.jpg' },
      { kind: 'video', width: 1280, height: 720, src: $P.pic(1280, 720, '#a65b7f'), state: 'done', file: '3.webp',
        link: 'https://x.com/file_fan/status/1/video/1',
        video: { file: '3.mp4', state: 'done', lines: 720, src: $V.webm, qualities: $V.qualities } } ] },
    thread: [], comments: [] });
  f.mediaFiles.step = 400; f.mediaFiles.fail = 0; window.__vfId = id; return true; })()" >/dev/null
expect "新存的那条在列表里（检查自己的准备）" "!!$P.rowOf(window.__vfId)"
ab eval "$P.openRow(window.__vfId); true" >/dev/null
expect "打开它：两张图、一个视频都画出来了（检查自己的准备）" "$P.zooms().length === 2 && !!$D.video()"
asked() { print -r -- "JSON.stringify(window.__fakeShell.mediaFiles.asked.filter((one) => one.path === '/v1/media/$1').at(-1))"; }

# —— 图上右键：照这一张下没下写
check "在下好的那张上点右键（检查自己的准备）" "$D.right($P.zooms()[0])"
expect "下好的：看大图、导出图片、删除已下载的图片，再隔一条线（防：下好了还写「下载」）" \
  "JSON.stringify($D.top().slice(0, 4)) === JSON.stringify(['查看大图', '导出图片', '删除已下载的图片', '—'])"
ab eval "$D.esc(); true" >/dev/null
expect "菜单关了（检查自己的准备）" "$D.menus().length === 0"
check "在没下的那张上点右键（检查自己的准备）" "$D.right($P.zooms()[1])"
expect "没下的：看大图、下载图片、导出图片（防：没下进资料库的图没法单独下）" \
  "JSON.stringify($D.top().slice(0, 4)) === JSON.stringify(['查看大图', '下载图片', '导出图片', '—'])"
# 「正在下载」那一下：假外框先停住（held）、看到了再放开，不靠赶上那一下（CI 挤时检查看晚了，待定第 127 张）
ab eval "window.__fakeShell.mediaFiles.held = true; $D.pick('下载图片'); true" >/dev/null
expect "点「下载图片」：叫后台下这一条里的这个文件，右下角「正在下载」（防：整条都下了，或者点了没动静）" \
  "$(asked download) === JSON.stringify({ path: '/v1/media/download', ids: [window.__vfId], file: '2.jpg' }) && $P.toasts().includes('正在下载')"
ab eval "window.__fakeShell.mediaFiles.held = false; true" >/dev/null
expect "下完：「已下载到资料库」（防：一直挂着「正在下载」）" "$P.last() === '已下载到资料库' && !$P.toasts().includes('正在下载')"
check "再在那张上点右键（检查自己的准备）" "$D.right($P.zooms()[1])"
expect "那张也成了下好的：删除已下载的图片（防：详情没跟着变，还让再下一遍）" "$D.top().includes('删除已下载的图片') && !$D.top().includes('下载图片')"
ab eval "$D.esc(); true" >/dev/null

# —— 看大图右上角：下载、导出两颗
ab eval "$P.zooms()[0].click(); true" >/dev/null
expect "看大图开着第一张（检查自己的准备）" "!!$P.qv() && $P.count() === '1 / 2'"
btn() { print -r -- "$S.\$('.qv [data-act=$1]')"; }
expect "右上角从左到右是下载、导出、关闭（防：按钮顺序和小样不一样）" \
  "JSON.stringify($S.\$\$('.qv-bar button').map((one) => one.dataset.act)) === JSON.stringify(['download', 'export', 'close'])"
check "下好的那张：下载那颗是勾，说「图片已下载」，悬停写「已下载到资料库」（防：看不出这张已经在资料库里）" \
  "$(btn download).dataset.state === 'done' && $(btn download).getAttribute('aria-label') === '图片已下载' && $(btn download).dataset.tip === '已下载到资料库'
  && !!$(btn download).querySelector('svg')"
check "导出那颗写「导出图片」（防：和下载分不清）" "$(btn export).getAttribute('aria-label') === '导出图片' && $(btn export).dataset.tip === '导出图片'"
ab eval "$(btn download).click(); true" >/dev/null
expect "点勾：出「删除已下载的图片」一项（防：点了又下一遍）" "JSON.stringify($P.menu().map((one) => one[0])) === JSON.stringify(['删除已下载的图片'])"
ab eval "$S.holdToasts(); $P.pick('删除已下载的图片'); true" >/dev/null
expect "删了：不弹确认，提示条说删了这张、多大、改为从原网站查看，带「撤销」；那颗换回「下载图片」（防：删了不知道，后悔了撤不回）" \
  "/^已删除已下载的图片（[0-9.]+ MB），改为从原网站查看\$/.test($P.last()) && !!$P.toastAction('撤销') && !$S.\$('.confirm')
  && $(btn download).dataset.state === 'remote' && $(btn download).getAttribute('aria-label') === '下载图片'"
check "删的是这一张（检查自己的准备）" "$(asked remove) === JSON.stringify({ path: '/v1/media/remove', ids: [window.__vfId], file: '1.webp' })"
# 下面翻两回图才去点「撤销」：上面先让提示条别自己走（shellHelpers.js 的 holdToasts；待定第 120 张）

# —— 翻图：照那一张的样子，不闪上一张的
ab eval "window.__vfStates = []; window.__vfWatch = new MutationObserver(() => window.__vfStates.push($(btn download)?.dataset.state));
  window.__vfWatch.observe($S.\$('.qv-bar'), { subtree: true, attributes: true, attributeFilter: ['data-state'] }); $P.key('ArrowRight'); true" >/dev/null
expect "翻到第二张（刚下好的）：是勾（检查自己的准备）" "$P.count() === '2 / 2' && $(btn download).dataset.state === 'done'"
check "翻过去这一下只换成了这张的样子，中间没闪过别的（防：先闪一下上一张的「下载」再变勾）" "JSON.stringify(window.__vfStates) === JSON.stringify(['done'])"
ab eval "window.__vfWatch.disconnect(); $P.key('ArrowLeft'); true" >/dev/null
expect "翻回第一张：还是刚删过的样子，没下" "$P.count() === '1 / 2' && $(btn download).dataset.state === 'remote'"

# —— 撤销：文件回来，勾跟着回来
ab eval "$P.toastAction('撤销').click(); $S.letToastsGo()" >/dev/null
expect "点「撤销」：看大图里那颗跟着回成勾（防：撤了文件回来了，按钮还写「下载图片」）" "$(btn download).dataset.state === 'done'"

# —— 在看大图里下：先灰着说「正在下载」，下好成勾；没下成说「图片下载失败」带「重试」
ab eval "$(btn download).click(); setTimeout(() => window.__qv.pick('删除已下载的图片'), 100); true" >/dev/null
expect "又删了（检查自己的准备）" "$(btn download).dataset.state === 'remote'"
ab eval "window.__vfSeen = [];
  window.__vfToastWatch = new MutationObserver(() => $P.toasts().forEach((one) => window.__vfSeen.includes(one) || window.__vfSeen.push(one)));
  window.__vfToastWatch.observe(document.body, { subtree: true, childList: true, characterData: true });
  $(btn export).click(); setTimeout(() => window.__qv.pick('PNG'), 100); true" >/dev/null
expect "删了以后在看大图里点导出：改从原网站取，先说「正在从原网站获取原图」，导得出来（防：还去资料库找刚删掉的那份，说找不到）" \
  "window.__vfSeen.includes('正在从原网站获取原图') && $P.last() === '已导出到「下载」：@file_fan 2026-10-22 1.png'"
ab eval "window.__vfToastWatch.disconnect(); true" >/dev/null
ab eval "window.__fakeShell.mediaFiles.held = true; $(btn download).click(); true" >/dev/null
expect "点下载：那颗灰着、写「正在下载」（防：下着又能点，排一遍又一遍）" \
  "$(btn download).dataset.state === 'pending' && $(btn download).disabled && $(btn download).getAttribute('aria-label') === '正在下载'"
ab eval "window.__fakeShell.mediaFiles.held = false; true" >/dev/null
expect "下好：成勾，说「已下载到资料库」" "$(btn download).dataset.state === 'done' && $P.last() === '已下载到资料库'"
ab eval "$(btn download).click(); setTimeout(() => window.__qv.pick('删除已下载的图片'), 100); true" >/dev/null
expect "再删一次（检查自己的准备）" "$(btn download).dataset.state === 'remote'"
ab eval "window.__fakeShell.mediaFiles.fail = 1; $(btn download).click(); true" >/dev/null
expect "没下成：说「图片下载失败」，带「重试」，那颗又能点（防：没下成也说好了，或者一直灰着）" \
  "$P.last() === '图片下载失败' && !!$P.toastAction('重试') && $(btn download).dataset.state === 'failed' && !$(btn download).disabled"
ab eval "window.__fakeShell.mediaFiles.fail = 0; $P.toastAction('重试').click(); true" >/dev/null
expect "点「重试」：下好成勾" "$P.last() === '已下载到资料库' && $(btn download).dataset.state === 'done'"
ab eval "$P.key('Escape'); true" >/dev/null
expect "Esc 关掉看大图" "!$S.\$('.qv')"

# —— 视频：存好了的多「删除已下载的视频」
check "在视频上点右键（检查自己的准备）" "$D.right($D.video())"
expect "视频上：下载视频、导出视频、删除已下载的视频，隔一条线，后面是这一条的菜单（防：存好的视频删不掉）" \
  "JSON.stringify($D.top().slice(0, 4)) === JSON.stringify(['下载视频', '导出视频', '删除已下载的视频', '—'])"
ab eval "$D.esc(); true" >/dev/null
expect "菜单关了（检查自己的准备）" "$D.menus().length === 0"
ab eval "$V.button(2).click(); true" >/dev/null
expect "播放器「⋯」里也有「删除已下载的视频」，在「下载视频」「导出视频」下面（防：只有右键里找得到）" \
  "(() => { const n = $V.items(0).map((one) => one.querySelector('.menu-name')?.textContent); return n.indexOf('删除已下载的视频') === n.indexOf('导出视频') + 1; })()"
ab eval "$V.pick('删除已下载的视频'); true" >/dev/null
expect "删了：叫后台删这个视频文件，提示条说删了视频、能撤销（防：删成了整条的图片和视频）" \
  "$(asked remove) === JSON.stringify({ path: '/v1/media/remove', ids: [window.__vfId], file: '3.mp4' })
  && /^已删除已下载的视频（[0-9.]+ MB），改为从原网站查看\$/.test($P.last()) && !!$P.toastAction('撤销')"
check "再在视频上点右键（检查自己的准备）" "$D.right($D.video())"
expect "删了以后没有「删除已下载的视频」了（防：删过了还让删，点了说没有）" "!$D.top().includes('删除已下载的视频') && $D.top()[0] === '下载视频'"
ab eval "$D.esc(); true" >/dev/null
no_page_errors "一张图、一个视频的下载和删除"
