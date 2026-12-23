# 网页检查：详情里的视频（媒体下载第 03 张；browserCheck.sh 拼进来跑，自己开页：lib/viewerPage.zsh，用它的 $P、$V 和 $S）。
# 视频在窗口里直接放，用 himind 自己的播放器（待定第 26 张）：没下的放原网站那一档（在线放），原网站拿不来、后台记着拿不到了的画「原视频已不可访问」；
# 没放时封面、正中的播放按钮，鼠标移上去右下角出「⋯」；放起来换成控制栏，「⋯」里是播放速度、清晰度（一行里直接挑）、下载视频、导出视频、在 X 上查看；喇叭上面竖着的音量条。
# 下载挑一档另下：先写「正在下载」，下好换成本机那份（正放着的等停下来再换）、那档打勾；没下成写原因。换清晰度接着放；同一时间只放一个；列表里原地放。
# 「原网站」能放的那段是 checks/pages/clip.webm，拿不来的是本机网页服务上没有的 missing.mp4。每个 ✓ 后面写着它防什么问题。
open_viewer
L="({ missing: 'http://127.0.0.1:$port/remote/missing.jpg' })"
expect "拿到了一小段能放的视频（检查自己的准备）" "typeof $V.webm === 'string'"

# —— 列表：视频封面画播放标记；原网站拿不来的写「原视频已不可访问」，不写「原图」
ab eval "$V.id = window.__fakeShell.add({ authorHandle: 'video_fan', lead: '两个视频', wire: { media: [
  { kind: 'video', width: 1280, height: 720, thumb: $P.pic(1280, 720, '#5b7fa6') }, { kind: 'video', width: 1280, height: 720, thumb: $L.missing } ] } }); true" >/dev/null
row_cells="[...($P.rowOf($V.id)?.querySelectorAll('.tw-media-cell') ?? [])]"
expect "列表里视频的封面画播放标记（防：列表里有视频，整页读不懂、一条都不出）" "$row_cells.length === 2 && $V.play(${row_cells}[0])"
expect "列表里原网站拿不来的视频封面：「原视频已不可访问」、没有播放标记（防：写成「原图已不可访问」）" "${row_cells}[1].textContent === '原视频已不可访问' && !$V.play(${row_cells}[1])"

# —— 详情：在线放的、原网站拿不来的、后台记着拿不到了的
ab eval "(() => { const f = window.__fakeShell, it = f.items.find((one) => one.id === $V.id);
  const video = (over) => ({ kind: 'video', width: 1280, height: 720, src: $P.pic(1280, 720, '#5b7fa6'), state: 'done', link: 'https://x.com/video_fan/status/1/video/1',
    video: { file: '2.mp4', state: 'remote', lines: 720, qualities: $V.qualities, ...over } });
  f.setDetail(it.id, { id: it.id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@video_fan/内容.md',
    root: { id: '1', url: it.url, author_handle: it.author_handle, author_name: it.author_name, text: '三个视频', published_at: it.published_at, quote: [], media: [
      video({ src: $V.webm }), video({ file: '4.mp4', src: 'http://127.0.0.1:$port/remote/missing.mp4' }), video({ file: '6.mp4', state: 'gone' }) ] },
    thread: [], comments: [] }); return true; })()" >/dev/null
ab eval "$P.openRow($V.id); true" >/dev/null
expect "没下的视频在窗口里放原网站那一档：封面是那张图，没有系统的播放条（防：没下就只能去 X 上看；又露出系统的播放条）" "(() => { const v = $V.player(0); return !!v && v.src === $V.webm && !v.controls && $V.cells()[0].querySelector('.player-poster img')?.src === $P.pic(1280, 720, '#5b7fa6') && !!$V.startButton(0) && v.readyState >= 1; })()"
expect "原网站拿不来的那个：换成「原视频已不可访问」，不留一个放不出来的黑框（防：点了播放才发现没了）" "!$V.player(1) && $V.cells()[1].textContent === '原视频已不可访问' && !$V.play($V.cells()[1])"
check "后台记着拿不到了的：直接画替换图，不去要；点了去 X 上看" "!$V.player(2) && $V.cells()[2].textContent === '原视频已不可访问' && $V.cells()[2].querySelector('a.tw-video')?.getAttribute('href') === 'https://x.com/video_fan/status/1/video/1'"
check "「⋯」平时藏着（防：每个视频顶着一个按钮挡画面）" "getComputedStyle($V.button(0)).opacity === '0'"
at=$(ab eval "$V.xy($V.player(0))" | tr -d '"'); ab mouse move ${=at} >/dev/null
expect "鼠标移到视频上：右下角出「⋯」（防：要先放起来、要右键才找得到下载）" "getComputedStyle($V.button(0)).opacity === '1' && $V.button(0).getAttribute('aria-label') === '更多'"
ab eval "$V.button(0).click(); true" >/dev/null
expect "点开：播放速度只有 0.5 倍、正常、2 倍，清晰度各档，都在一行里直接挑、选着现在的；下面是下载视频、导出视频、在 X 上查看（防：下载、清晰度没地方找；倍速列一长串）" \
  "JSON.stringify($V.choices()) === JSON.stringify([['播放速度', '0.5 倍', '正常 ✓', '2 倍'], ['清晰度', '360p', '720p ✓', '1080p']])
  && JSON.stringify($V.menu().map((one) => one[0])) === JSON.stringify(['下载视频', '导出视频', '在 X 上查看'])"
expect "两行的小胶囊左右对齐、和名字在一行上，选着的亮块正好垫在那一格（防：参差不齐、换行、亮块歪了）" "(() => { const r = $V.rows(); const [a, b] = r.map((one) => one.querySelector('.menu-choices-set').getBoundingClientRect()); return a.left === b.left && a.right === b.right && r.every((one) => { const on = one.querySelector('.menu-choice[aria-checked=true]').getBoundingClientRect(), lens = one.querySelector('.menu-choices-lens').getBoundingClientRect(); return $V.level(one.querySelector('.menu-name'), one.querySelector('.menu-choices-set')) && Math.abs(on.left - lens.left) <= 0.5 && Math.abs(on.width - lens.width) <= 0.5 && Math.abs(on.top - lens.top) <= 0.5; }); })()"
check "菜单浮在「⋯」上面、右边和它对齐、深色（防：往下掉出画面；浅色的一块压在视频上）" "(() => { const m = $V.levels()[0].getBoundingClientRect(), b = $V.button(0).getBoundingClientRect(); return Math.round(b.top - m.bottom) === 6 && Math.abs(m.right - b.right) <= 0.1 && $V.levels()[0].dataset.tone === 'dark'; })()"
ab press ArrowDown >/dev/null; ab press ArrowDown >/dev/null; ab press ArrowDown >/dev/null; ab press ArrowUp >/dev/null
check "键盘也走得到：↓ 停过播放速度、清晰度、下载视频，↑ 回到清晰度（防：直接挑的那两行键盘够不着）" "$V.rows()[1].hasAttribute('data-highlighted') && !$V.rows()[0].hasAttribute('data-highlighted')"
ab eval "$V.pick('下载视频'); true" >/dev/null
expect "下载视频 ▸：各档、每档约多大，估不出的写明；没下的哪档都不打勾（防：不知道下哪档多大）" "JSON.stringify($V.menu(1)) === JSON.stringify([['360p', '约 1 MB', 'false'], ['720p', '约 17 MB', 'false'], ['1080p', '大小未知', 'false']])"
# 第二级刚弹出来，等它停稳再量（原来用 check 当场量，CI 里偶发没过，三样写在一句里也看不出是哪样，待定 73）；没成立时印出各自的数
expect "大小和几 p 写在一行上（防：乱换行）" "$V.items(1).every((one) => $V.level(one.querySelector('.menu-name'), one.querySelector('.menu-value')))"
expect "每行和上一级的一样高（防：有的行高出一截）" "(() => { const rows = $V.items(1).map((one) => one.offsetHeight), first = $V.items(0)[0].offsetHeight; return rows.every((one) => one === first) || JSON.stringify({ 这一级各行: rows, 上一级第一行: first }); })()"
expect "这一级不低过上一级的底边（防：往下掉盖住控制栏）" "(() => { const mine = $V.levels()[1].getBoundingClientRect().bottom, above = $V.levels()[0].getBoundingClientRect().bottom; return mine <= above + 0.5 || JSON.stringify({ 这一级底边: mine, 上一级底边: above }); })()"
# 上一级还在出来的动画里（从角上放大，比停稳时小一圈）就点开下一级：把上一级的动画停在刚开始那一刻再点（待定 170：CI 里机器忙时偶发低一点几像素）
ab press Escape >/dev/null
expect "Esc 先收下一级" "$V.levels().length === 1"
ab press Escape >/dev/null
expect "再按 Esc 关掉菜单" "$V.levels().length === 0"
ab eval "$(cat <<'JS'
(() => {
  const V = window.__vd;
  window.__vdEarly = '';
  V.button(0).click();
  setTimeout(() => {
    const [grow] = V.levels()[0]?.getAnimations() ?? [];
    if (!grow) { window.__vdEarly = '上一级没有出来的动画'; return; }
    grow.pause();
    grow.currentTime = 0;
    V.pick('下载视频');
    setTimeout(() => {
      V.levels().forEach((one) => one.getAnimations().forEach((a) => a.finish()));
      window.__vdEarly = 'done';
    });
  });
  return true;
})()
JS
)" >/dev/null
expect "上一级刚开始放大就点开下一级：都停稳以后，这一级照样不低过上一级的底边（防：照动画里那一刻量，低一两个像素停在那儿）" \
  "window.__vdEarly === 'done' && $V.levels().length === 2 && (() => { const [above, mine] = $V.levels().map((one) => one.getBoundingClientRect().bottom);
    return mine <= above + 0.5 || JSON.stringify({ 这一级底边: mine, 上一级底边: above }); })() || window.__vdEarly"
ab eval "$pace.hold('videoDownload'); $V.pick('1080p', 1); true" >/dev/null
expect "挑 1080p：叫后台下这一档，提示条说下好了换掉原来那份（防：以为会多存一份）" "JSON.stringify(window.__fakeShell.video.asked.at(-1)) === JSON.stringify({ id: $V.id, file: '2.mp4', lines: 1080 }) && $V.toasts().includes('正在下载 1080p，完成后将替换原有版本')"
expect "在下：时长那里写「正在下载 1080p」，照旧能放原网站那档（防：点了没反应，以为没点上）" "$V.note(0) === '正在下载 1080p' && $V.player(0)?.src === $V.webm"
at=$(ab eval "$V.player(0).muted = true; $V.player(0).loop = true; $V.xy($V.startButton(0))" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null
expect "点一下封面就放：封面收走，底下出控制栏，键盘归播放器（防：点了没反应；按空格把详情关了）" "!$V.player(0).paused && !$V.startButton(0) && !!$V.cells()[0].querySelector('.player-bar') && document.activeElement === $V.cells()[0].querySelector('.player[data-keys]')"
expect "「正在下载」那句跟着收进控制栏（防：一直盖在画面上）" "$V.cells()[0].querySelector('.player-controls .player-note')?.textContent === '正在下载 1080p'"
ab press Space >/dev/null
expect "空格：停下，详情还开着（防：空格把详情关了）" "$V.player(0)?.paused === true"
ab press Space >/dev/null
expect "视频放起来了（检查自己的准备）" "!$V.player(0).paused"
ab eval "$pace.release('videoDownload')" >/dev/null
expect "正放着时下好了：不马上换地址，接着放原网站那份（防：一下好就从头放）" "$V.cells()[0].dataset.video === 'done' && $V.player(0)?.src === $V.webm && !$V.player(0).paused"
ab eval "$V.player(0).pause(); true" >/dev/null
expect "停下来再换：换成本机那份，「在下」那句没了（防：下好了还在放原网站的）" "$V.cells()[0].dataset.video === 'done' && $V.player(0)?.src === 'himind://files/item/' + $V.id + '/2.mp4?v=1080p' && $V.note(0) === ''"
ab eval "$V.button(0).click(); true" >/dev/null
expect "「⋯」点开了（检查自己的准备）" "$V.menu().length > 1"
ab eval "$V.pick('下载视频'); true" >/dev/null
expect "再点开：1080p 打着勾（防：不知道现在存的是哪档）" "JSON.stringify($V.menu(1).map((one) => one[2])) === JSON.stringify(['false', 'false', 'true'])"
ab eval "window.__vdAsked = window.__fakeShell.video.asked.length; $V.pick('1080p', 1); true" >/dev/null
check "挑已经存好的那档：不再下（防：白白重下一遍）" "window.__fakeShell.video.asked.length === window.__vdAsked"

ab eval "window.__fakeShell.video.failure = '无法连接网络'; $V.button(0).click(); true" >/dev/null
expect "「⋯」点开了（检查自己的准备）" "$V.menu().length > 1"
ab eval "$V.pick('下载视频'); true" >/dev/null
expect "菜单又开了（再点一次「⋯」）" "$V.menu(1).length === 3"
ab eval "$V.pick('360p', 1); true" >/dev/null
expect "没下成：写哪档没下成、为什么（防：一直写「正在下载」，不知道停了）" "$V.note(0) === '360p 下载失败：无法连接网络' && $V.cells()[0].dataset.video === 'failed'"
ab eval "window.__fakeShell.video.failure = null; true" >/dev/null

# —— 换清晰度、同一时间只放一个、列表里原地放
ab eval "$V.addTwo()" >/dev/null
ab eval "$P.openRow($V.two); true" >/dev/null
expect "两个视频都画出来了（检查自己的准备）" "!!$V.startButton(0) && !!$V.startButton(1) && $V.player(1).readyState >= 1"
play_one 0
expect "控制栏画出来了（检查自己的准备：点了播放才有）" "!!$V.cells()[0].querySelector('.player-bar')"
# 鼠标停到控制栏上，它就不收（防：机器慢，两秒没动静它正往下收，菜单照半路的位置摆）
at=$(ab eval "$V.xy($V.cells()[0].querySelector('.player-bar'))" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null
expect "第一个放起来了，控制栏也出来了（检查自己的准备：play() 一叫就算在放，控制栏要等下一拍，CI 里慢）" "!$V.player(0).paused && !!$V.cells()[0].querySelector('.player-more') && \
  $V.cells()[0].querySelector('.player-controls').getAnimations().length === 0"
ab eval "$V.cells()[0].querySelector('.player-more').click(); true" >/dev/null
expect "「⋯」点开了（检查自己的准备）" "$V.menu().length > 1"
check "菜单让开整条控制栏：底边离控制栏 6、右边和控制栏对齐（防：盖住进度条）" "(() => { const m = $V.levels()[0].getBoundingClientRect(), b = $V.cells()[0].querySelector('.player-bar').getBoundingClientRect(); return Math.abs(b.top - m.bottom - 6) < 1 && Math.abs(b.right - m.right) <= 0.1; })()"
ab eval "$V.choose('2 倍'); true" >/dev/null
expect "挑 2 倍：马上换，菜单不关，选着的换过来（防：要重开一回才知道换没换）" "$V.player(0).playbackRate === 2 && $V.choices()[0][3] === '2 倍 ✓' && $V.levels().length === 1"
ab eval "$V.choose('1080p'); true" >/dev/null
expect "挑 1080p：换成那一档的地址、接着放，不叫后台下（防：换清晰度从头放、把存着的换掉了）" "$V.player(0).src === $V.webm + '#1080' && !$V.player(0).paused && $V.player(0).playbackRate === 2 && window.__fakeShell.video.asked.every((one) => one.id !== $V.two)"
ab press Escape >/dev/null
# 控制栏还在从底下滑上来就点「⋯」：把滑的那一下停在刚开始再点，点开了再放它滑到头（待定 218：照滑到一半的摆，它滑到位菜单不跟着挪）
expect "菜单收了（检查自己的准备）" "$V.levels().length === 0"
ab eval --stdin >/dev/null <<JS
(() => {
  const bar = $V.cells()[0].querySelector('.player-controls');
  Object.assign(bar.style, { transition: 'none', translate: '0 8px' });
  void bar.offsetHeight;
  Object.assign(bar.style, { transition: '', translate: '' });
  void bar.offsetHeight;
  window.__vdSlide = bar.getAnimations().find((one) => one.transitionProperty === 'translate');
  window.__vdSlide.pause();
  window.__vdSlide.currentTime = 0;
  $V.cells()[0].querySelector('.player-more').click();
  return true;
})()
JS
expect "「⋯」点开了，控制栏还停在底下 8 像素（检查自己的准备）" "$V.menu().length > 1 && getComputedStyle($V.cells()[0].querySelector('.player-controls')).translate === '0px 8px'"
ab eval "window.__vdSlide.finish(); true" >/dev/null
expect "控制栏还在往上滑时点「⋯」：它滑到位以后，菜单底边离它还是 6（防：点得快，菜单压在控制栏上）" "(() => {
  const menu = $V.levels()[0].getBoundingClientRect().bottom, bar = $V.cells()[0].querySelector('.player-bar').getBoundingClientRect().top;
  return Math.abs(bar - menu - 6) < 1 || JSON.stringify({ 菜单底边: menu, 控制栏上沿: bar }); })()"
ab press Escape >/dev/null
# 音量：指着喇叭，上面竖着浮出来；拖的时候跟手，拖出去没松手不收，松了手鼠标不在上面才收
V_pop="$V.cells()[0].querySelector('.player-volume-pop')"; V_slide="$V.cells()[0].querySelector('.player-volume-slider')"
ab eval "$V.player(0).volume = 0.5; $V.player(0).muted = false; true" >/dev/null
check "音量条平时收着（防：一直竖在画面上）" "getComputedStyle($V_pop).visibility === 'hidden'"
at=$(ab eval "$V.xy($V.cells()[0].querySelector('.player-volume .player-btn'))" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null
expect "指着喇叭：音量条竖着浮在喇叭正上面、和喇叭一样宽，控制栏里别的不动（防：往横里撑开，把进度条挤短）" "(() => { const box = $V_pop.firstElementChild.getBoundingClientRect(), btn = $V.cells()[0].querySelector('.player-volume .player-btn').getBoundingClientRect(), bar = $V.cells()[0].querySelector('.player-bar').getBoundingClientRect(); return getComputedStyle($V_pop.firstElementChild).opacity === '1' && box.height > box.width * 2 && Math.abs(box.left - btn.left) < 1 && Math.abs(box.width - btn.width) < 1 && Math.abs(bar.top - box.bottom - 6) < 1; })()"
at=$(ab eval "$V.xy($V_slide)" | tail -1 | tr -d '"'); x=${at% *}; y=${at#* }
gap=$(ab eval "(() => { const box = $V_pop.firstElementChild.getBoundingClientRect(); return Math.round(box.bottom + 3); })()" | tail -1 | tr -d '"')
ab mouse move $x $gap >/dev/null; sleep 0.5
check "从喇叭移到音量条上，停在中间那道缝里也不收（防：隔着一道缝，够不着）" "getComputedStyle($V_pop.firstElementChild).opacity === '1'"
ab mouse move $x $y >/dev/null; ab mouse down >/dev/null; ab mouse move $x $((y - 20)) >/dev/null
expect "按住往上拖：音量跟着变大，圆钮在鼠标底下（防：方向反了、不跟手）" "$V.player(0).volume > 0.6 && (() => { const r = $V_slide.querySelector('.player-thumb').getBoundingClientRect(); return Math.abs(r.top + r.height / 2 - ($y - 20)) <= 1; })()"
ab mouse move $((x + 60)) $((y + 30)) >/dev/null; sleep 0.4
check "拖出去没松手：不收，照样跟着（防：手一歪就断了）" "getComputedStyle($V_pop.firstElementChild).opacity === '1' && $V.player(0).volume < 0.3"
ab mouse up >/dev/null
expect "松手：收起来，视频照放（防：松手那一下被当成点画面，停了）" "getComputedStyle($V_pop).visibility === 'hidden' && !$V.player(0).paused"
ab eval "$V.player(0).muted = true; true" >/dev/null
# 真的全屏：菜单画在全屏的画面上，点得中
at=$(ab eval "$V.xy($V.cells()[0].querySelector('.player-bar > button:last-child'))" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null
expect "全屏了（检查自己的准备）" "document.fullscreenElement === $V.cells()[0].querySelector('.player') && innerHeight - document.fullscreenElement.getBoundingClientRect().height === 0"
at=$(ab eval "$V.xy($V.cells()[0].querySelector('.player-more'))" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null
expect "全屏里点「⋯」：菜单画在全屏的画面上（防：全屏时换不了倍速、清晰度）" "$V.levels().length === 1 && document.fullscreenElement.contains($V.levels()[0]) && $V.choices()[0][3] === '2 倍 ✓'"
sleep 0.4
at=$(ab eval "$V.xy($V.rows()[0].querySelector('.menu-name'))" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null
sleep 0.4
check "点菜单的空处：视频不停，菜单还开着（防：穿到画面上，一点就停）" "!$V.player(0).paused && $V.levels().length === 1"
at=$(ab eval "$V.xy($V.rows()[0].querySelectorAll('.menu-choice')[1])" | tail -1 | tr -d '"'); ab mouse move ${=at} >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null
expect "全屏里挑「正常」：换过来，视频照放（防：菜单看得见、点不中）" "$V.player(0).playbackRate === 1 && !$V.player(0).paused"
ab press Escape >/dev/null
ab eval "document.exitFullscreen?.().catch(() => {}); true" >/dev/null
expect "菜单开着时退出全屏：菜单跟着关，详情还开着（防：菜单留在原地）" "!document.fullscreenElement && $V.cells().length === 2 && $V.levels().length === 0 && !document.querySelector('.menu')"
ab eval "$V.keys = (key, code) => { Object.defineProperty(document, 'fullscreenElement', { value: $V.cells()[0].querySelector('.player'), configurable: true }); window.dispatchEvent(new KeyboardEvent('keydown', { key, code, bubbles: true, cancelable: true })); delete document.fullscreenElement; }; $V.keys('Escape', 'Escape'); $V.keys('j', 'KeyJ'); true" >/dev/null
sleep 0.3
check "全屏着按 Esc、J：详情不退、不换条（防：退全屏把详情也关了；在看不见的列表上换条）" "$V.cells().length === 2 && !$V.player(0).paused"
play_one 1
expect "放第二个：第一个自己停（防：两个一起出声）" "!$V.player(1).paused && $V.player(0).paused"

row_video="(() => { const row = $P.rowOf($V.two); return row ? [...row.querySelectorAll('.tw-media-cell')] : []; })()"
expect "列表里视频正中是能点的播放按钮（防：列表里只能看不能放）" "$row_video.length === 2 && $row_video.every((one) => one.querySelector('button.tw-play-here')?.getAttribute('aria-label') === '播放')"
ab eval "${row_video}[0].querySelector('.tw-play-here').click(); true" >/dev/null
expect "点了就在这一格里放，详情里那个自己停（防：跳去详情；两边一起出声）" "(() => { const v = ${row_video}[0]?.querySelector('video.player-video'); if (!v) return false; v.muted = true; v.loop = true; if (v.paused) v.play(); return !v.paused && $V.player(1).paused; })()"
check "列表里放着的不抢键盘（防：空格、↑↓ 在列表里不管用了）" "!${row_video}[0].querySelector('.player[data-keys]')"
ab eval "$P.openRow($V.id); true" >/dev/null
expect "换去看别的一条（检查自己的准备）" "$V.cells().length === 3"
ab eval "window.__vdRow = ${row_video}[0].querySelector('video.player-video').currentSrc; ${row_video}[0].querySelector('.player').click(); true" >/dev/null
check "点列表里放着的画面：不打开那一条（防：想停一下，详情跳走了）" "$V.cells().length === 3"
ab eval "${row_video}[1].querySelector('.tw-media-cell, .picture')?.click(); true" >/dev/null
expect "点封面别的地方：照旧打开详情（防：整个封面都成了播放按钮，打不开详情）" "$V.cells().length === 2"
ab eval "document.querySelectorAll('video.player-video').forEach((one) => one.pause()); true" >/dev/null
ab mouse move 1200 880 >/dev/null
no_page_errors "详情里的视频"
