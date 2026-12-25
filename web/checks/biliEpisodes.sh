# 网页检查：哔哩哔哩的视频在 himind 里看（哔哩哔哩这条线第 07 张）；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S。
# 多集的列出每一集：收着露五行、展开看整列，点没下的那一集先下、下完接着放，没下成的写明、点了重试，看到第几集记着；
# 没下到本机的点封面在播放区里放哔哩哔哩官方的播放器（检查里换成 checks/pages/bili-player.html，不连外网），下面一句说是 360P、能下到本机。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__be = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$;
  const PLAYER = (p) => `https://player.bilibili.com/player.html?bvid=BV1Fake00024&p=${p}&autoplay=1&danmaku=0`;
  const LINK = (p) => `https://www.bilibili.com/video/BV1Fake00024?p=${p}`;
  const NAMES = ['认识刨子', '磨刨刀', '刨第一块板', '画线和量尺寸', '锯子怎么拿才不会歪', '开第一个榫', '凿榫眼', '试着装一次', '修到刚好能敲进去', '做四条腿', '斜腿的角度怎么量'];
  const say = (text) => ({ state: 'done', progress: 1, models: { transcribed: '哔哩哔哩自动字幕' },
    segments: [{ start: 0.5, end: 8, text: `${text}开头` }, { start: 72, end: 75, text: `${text}中间` }] });
  // 编一条多集的：total 集，存的时候在看第 page 集，done 里的下好了
  const add = (total, page, done = []) => {
    const parts = Array.from({ length: total }, (_, k) => ({ file: `${k + 1}.mp4`, page: k + 1, title: NAMES[k] ?? `第 ${k + 1} 课 收尾和打磨`, seconds: 300 + k * 45,
      state: done.includes(k + 1) ? 'done' : 'remote', play: done.includes(k + 1) ? window.__beClip : '', clip: window.__beClip, uncaptioned: 'unopened' }));
    const id = F().add({ authorHandle: '虚构的木工', lead: `做一张小板凳（全 ${total} 集）`, wire: {
      source: 'bili', url: 'https://www.bilibili.com/video/BV1Fake00024', author_id: '900001', author_name: '虚构的木工', duration: '5:00',
      stats: { likes: 3100, replies: 12, reposts: 5, views: 88000 },
      media: [{ kind: 'video', width: 1920, height: 1080, thumb: F().picture(94, 1920, 1080) }] } });
    F().putMedia({ id, kind: 'video', summary: '从认识刨子开始，一直做到能用的小板凳。', ratio: { width: 1920, height: 1080 }, page, file: `${page}.mp4`,
      state: parts[page - 1].state, play: parts[page - 1].play, player: PLAYER(page), link: LINK(page), parts,
      counts: { views: 1286000, likes: 94000, coins: 51000, favorites: 217000 } });
    return id;
  };
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const rows = () => [...(d('.eps')?.querySelectorAll('.ep') ?? [])];
  const row = (n) => rows().find((one) => one.querySelector('.ep-num').textContent === `${n}`);
  const text = (n, sel) => row(n)?.querySelector(sel)?.textContent ?? null;
  const box = (one) => one.getBoundingClientRect();
  const number = (one) => Number(one.querySelector('.ep-num').textContent);
  // 收着的那一格里真看得见的是第几集到第几集
  const shown = () => { const frame = box(d('.eps-box'));
    return rows().filter((one) => box(one).top >= frame.top - 0.6
      && box(one).bottom <= frame.bottom + 0.6).map(number); };
  const current = () => rows().filter((one) => one.getAttribute('aria-current') === 'true').map(number).join();
  const tabs = () => rows().filter((one) => one.tabIndex === 0).length;
  const downloads = () => F().mediaFiles.asked.filter((one) => one.path === '/v1/media/download');
  const video = () => d('.player video');
  const playing = () => Boolean(video() && !video().paused && video().played.length > 0);
  const frame = () => d('.vd-embed iframe');
  const asked = () => new URL(frame()?.src ?? 'about:blank').searchParams;
  const note = () => d('[data-online]');
  const caption = () => d('.vd-src')?.textContent ?? null;
  const links = () => F().sent.filter((one) => one.type === 'open').map((one) => one.url);
  const lines = () => [...(d('.vt-body')?.querySelectorAll('.vt-seg') ?? [])];
  return { S, F, add, say, card, d, rows, row, text, box, shown, current, tabs, downloads, video, playing, frame, asked, note, caption, links, lines };
})();
window.__shell.sampleClip().then((src) => { window.__beClip = src; });
// 没人真点过的页面，浏览器只许静音的自己放起来；那一小段几秒就放完，循环着放，「正在放」才看得见
document.addEventListener('loadstart', (event) => Object.assign(event.target, { muted: true, loop: true }), true);
true
JS
)" >/dev/null
E=window.__be
M=window.__fakeShell.mediaFiles
expect "拿到了一小段能放的视频，侧栏里有哔哩哔哩那一行（检查自己的准备）" "!!window.__beClip && !!$S.\$('.sb-nav [data-source=\"bili\"]')"
ab eval "window.__beMany = $E.add(24, 10, [10, 11]); window.__beFew = $E.add(3, 2); $S.\$('.sb-nav [data-source=\"bili\"]').click()" >/dev/null
expect "哔哩哔哩的列表里有这两条（检查自己的准备）" "!!$E.card(window.__beMany) && !!$E.card(window.__beFew)"

if section 1 选集; then
ab eval "$E.card(window.__beMany).click()" >/dev/null
expect "二十四集的：写着一共几集、下了几集、总长，只露五行，正在看的第 10 集在第二行（防：看不出下了哪些；一打开几十行把简介挤没了；正在看的那一集露不出来）" \
  "$E.d('.eps-h')?.textContent === '共 24 集' && $E.d('.eps-facts').textContent === '已下载 2 集 · 总长 5 小时 27 分' \
  && $E.shown().join() === '9,10,11,12,13' && $E.current() === '10' \
   || JSON.stringify([$E.d('.eps-facts')?.textContent, $E.rows().length && $E.shown(), $E.current()])"
check "露不出来的行按 Tab 走不到，信息行不再写时长（防：焦点跑到看不见的地方；写着一集的时长，像是整条的）" \
  "$E.tabs() === 5 && !/时长/.test($E.d('.vd-meta').textContent) || $E.tabs()"
check "一行 36 高，编号和上面「共 24 集」左边对齐，字上下居中，右边那一格贴着这一栏的右边（防：行高不齐、左右差一截）" \
  "(() => { const r = $E.row(12), b = $E.box(r), head = $E.box($E.d('.eps-h')), sum = $E.box($E.d('.vd-sum'));
    const mid = (one) => { const x = $E.box(one); return (x.top + x.bottom) / 2; };
    const got = [b.height, $E.box(r.querySelector('.ep-num')).left - head.left, mid(r.querySelector('.ep-t')) - mid(r), mid(r.querySelector('.ep-d')) - mid(r),
      $E.box(r.querySelector('.ep-s')).right - sum.right, sum.top - $E.box($E.d('.eps-box')).bottom];
    return (got[0] === 36 && got.slice(1, 5).every((n) => Math.abs(n) <= 0.6) && Math.abs(got[5] - 16) <= 0.6) || JSON.stringify(got); })()"
check "简介下面 16 一行数字：发布那天、播放、点赞、投币、收藏，和 YouTube 的一个样子（防：几个数挤在一起、单位漏了）" \
  "(() => { const line = $E.d('.vd-counts');
    const said = [...line.querySelectorAll('.counts-part')].slice(1).map((one) => one.textContent).join('｜');
    const away = $E.box(line).top - $E.box($E.d('.vd-sum')).bottom;
    return (said === '129万次播放｜9.4万点赞｜5.1万投币｜22万收藏' && Math.abs(away - 16) < 0.6) || JSON.stringify([said, away]); })()"
ab eval "$E.d('.eps-all').click()" >/dev/null
expect "「展开全部」：整列都露出来，按钮换成「收起」（防：后面几集找不到）" \
  "$E.shown().length === 24 && $E.tabs() === 24 && $E.d('.eps-all').textContent === '收起' \
  && $E.d('.eps-all').getAttribute('aria-expanded') === 'true' || $E.shown().length"
ab eval "$E.d('.eps-all').click()" >/dev/null
expect "「收起」：回到五行，正在看的还在第二行" "$E.shown().join() === '9,10,11,12,13' && $E.tabs() === 5"

# —— 下好的一集直接放
ab eval "$E.row(11).click()" >/dev/null
expect "点下好的第 11 集：换成它、直接放，编号换成跳动的短条，这一列跟着走一行（防：点了还是上一集；换过去停着不放）" \
  "$E.current() === '11' && $E.playing() && $E.row(11).dataset.playing === 'true' && $E.shown().join() === '10,11,12,13,14' && $E.downloads().length === 0 \
   || JSON.stringify([$E.current(), $E.video()?.paused, $E.row(11)?.dataset.playing, $E.shown()])"
check "文字稿说的是这一集没打开过（防：写成整条没带来字幕）" "$E.d('.vt-why')?.textContent === '保存时未打开这一集，未获取到字幕。打开这一集重新抓取可补上字幕。'"
ab eval "$E.row(11).click()" >/dev/null
expect "再点正在放的那一集：停下，短条收起来（防：从头再放一遍）" "$E.video().paused && !$E.row(11).dataset.playing"
no_page_errors "哔哩哔哩选集"
fi

if section 2 点没下的那一集; then
ab eval "$E.card(window.__beMany).click()" >/dev/null
expect "选集在（检查自己的准备）" "$E.rows().length === 24"
ab eval "$pace.hold('mediaFiles'); $M.progress = null; $E.row(12).click()" >/dev/null
expect "点没下的第 12 集：换到它、叫后台只下这一集，那一行写「等待下载」，封面写完了会接着放（防：下错一集；把整门课都下下来；点了没反应）" \
  "$E.current() === '12' && JSON.stringify($E.downloads()) === JSON.stringify([{ path: '/v1/media/download', ids: [window.__beMany], file: '12.mp4' }]) \
   && $E.text(12, '.ep-d') === '等待下载' && $E.caption() === '第 12 集 · 正在下载 · 完成后播放' \
  || JSON.stringify([$E.current(), $E.downloads(), $E.text(12, '.ep-d'), $E.caption()])"
ab eval "$M.progress = 34; window.__fakeShell.refresh(window.__beMany, '做一张小板凳（全 24 集）')" >/dev/null
expect "下到几成跟着变：那一行一圈进度、封面上的数一样（防：长视频下几分钟，看不出动没动）" \
  "$E.text(12, '.ep-d') === '34%' && $E.row(12).querySelector('[role=progressbar]')?.getAttribute('aria-valuenow') === '34' \
  && $E.caption() === '第 12 集 · 正在下载 34% · 完成后播放' || $E.caption()"
ab eval "$pace.release('mediaFiles')" >/dev/null
expect "下完还停在这一集：自己接着放（防：下完了还要再点一回）" "$E.row(12).dataset.state === 'done' && $E.playing() && $E.row(12).dataset.playing === 'true'"
ab eval "$pace.hold('mediaFiles'); $E.row(13).click()" >/dev/null
expect "点第 13 集，在下（检查自己的准备）" "$E.row(13)?.dataset.state === 'pending' && $E.caption()?.startsWith('第 13 集')"
ab eval "$E.row(12).click()" >/dev/null
expect "没等它下完就换回第 12 集：放第 12 集（检查自己的准备）" "$E.current() === '12' && $E.playing()"
ab eval "$E.video().pause(); $pace.release('mediaFiles')" >/dev/null
expect "第 13 集下完了也不抢过来放（防：正看着别的一集，画面忽然换掉）" "$E.row(13).dataset.state === 'done' && $E.current() === '12' && $E.video().paused"
no_page_errors "哔哩哔哩选集：点没下的那一集"
fi

if section 3 没下成和记着第几集; then
ab eval "$E.card(window.__beMany).click()" >/dev/null
expect "选集在（检查自己的准备）" "$E.rows().length === 24"
ab eval "$M.fail = 1; $M.reason = '无法连接网络'; $E.row(9).click()" >/dev/null
expect "没下成：那一行写「下载失败」，信息行下面写原因（防：点了就没下文）" \
  "$E.text(9, '.ep-d') === '下载失败' && $E.row(9).dataset.tip === '无法连接网络，点击重新下载' && $E.d('[data-missing=failed] .vd-callout-s')?.textContent === '无法连接网络'"
ab eval "$M.fail = 0; $M.reason = null; $E.row(9).click()" >/dev/null
expect "点那一行就是重试，下好了接着放（防：只能去别处找重试）" "$E.row(9).dataset.state === 'done' && $E.playing() && !$E.d('[data-missing]')"
ab eval "$E.card(window.__beFew).click()" >/dev/null
expect "只有三集的：全列着、没有「展开全部」，在看第 2 集（防：三集也要点一下才看得全）" \
  "$E.d('.eps-h')?.textContent === '共 3 集' && $E.shown().join() === '1,2,3' && !$E.d('.eps-all') && $E.current() === '2'"
ab eval "$E.card(window.__beMany).click()" >/dev/null
expect "再回到那二十四集的：还是第 9 集，停着不自己放（防：每回都跳回存的那一集；一打开就出声）" "$E.current() === '9' && $E.video() && $E.video().paused && !$E.row(9).dataset.playing"
no_page_errors "哔哩哔哩选集：没下成和记着第几集"
fi

if section 4 点封面马上放; then
ab eval "$E.card(window.__beFew).click()" >/dev/null
expect "没下的第 2 集：露封面、写第几集在线播放（检查自己的准备）" "$E.current() === '2' && $E.caption() === '第 2 集 · 在线播放' && !$E.frame()"
ab eval "$E.d('.vd-poster').click()" >/dev/null
expect "点封面：在播放区里放哔哩哔哩的播放器、放的是这一集，不打开浏览器、不下载（防：跳出去看；放成第一集）" \
  "$E.d('.vd-embed')?.dataset.phase === 'ready' && $E.asked().get('bvid') === 'BV1Fake00024' && $E.asked().get('p') === '2' \
  && !$E.asked().get('t') && $E.links().length === 0 \
   && !$M.asked.some((one) => one.path === '/v1/media/download' && one.ids[0] === window.__beFew) || $E.frame()?.src"
check "框上写明照常带来路（防：跟着整页不带来路，哔哩哔哩的视频服务器拒绝，画面一直黑着）" "$E.frame().referrerPolicy === 'strict-origin-when-cross-origin'"
check "框铺满播放区，角跟着圆（防：露出一条黑边）" \
  "(() => { const a = $E.box($E.frame()), b = $E.box($E.d('.vd-player')); \
  return ['left', 'top', 'right', 'bottom'].every((k) => Math.abs(a[k] - b[k]) < 0.6); })()"
expect "下面写明现在是 360P、能下到本机（防：以为只有这么糊）" \
  "$E.note()?.dataset.online === 'remote' && $E.note().querySelector('.vd-callout-t').textContent === '正在以 360P 在线播放' \
  && $E.note().querySelector('button').textContent === '下载'"
ab eval "$pace.hold('mediaFiles'); $M.progress = 8; $E.note().querySelector('button').click()" >/dev/null
expect "点「下载」：写着下到几成，在线的照样放着（防：一点下载画面就没了）" \
  "$E.note()?.dataset.online === 'pending' && $E.note().querySelector('.vd-callout-t').textContent === '正在下载 8%' && !!$E.frame() || $E.note()?.textContent"
ab eval "window.__beFrame = $E.frame(); $pace.release('mediaFiles')" >/dev/null
expect "下好了：不打断正在看的，给一颗「播放本机视频」（防：看到一半跳回开头）" \
  "$E.note()?.dataset.online === 'done' && $E.frame() === window.__beFrame && $E.note().querySelector('button').textContent === '播放本机视频'"
ab eval "$E.note().querySelector('button').click()" >/dev/null
expect "点了换成 himind 自己的播放器、接着放，那一句收走" "!$E.frame() && !$E.note() && $E.playing()"
no_page_errors "哔哩哔哩点封面马上放"
fi

if section 5 从文字稿那一秒放、没联网; then
ab eval "window.__beSaid = $E.add(3, 1); $E.F().putMedia({
  id: window.__beSaid, kind: 'video', summary: '带着字幕的。', page: 1, file: '1.mp4', state: 'remote', play: '',
  player: 'https://player.bilibili.com/player.html?bvid=BV1Fake00024&p=1&autoplay=1&danmaku=0', link: 'https://www.bilibili.com/video/BV1Fake00024?p=1',
  parts: [{ file: '1.mp4', page: 1, title: '认识刨子', seconds: 500, state: 'remote', transcript: $E.say('第一集') },
    { file: '2.mp4', page: 2, title: '磨刨刀', seconds: 600, state: 'remote', clip: window.__beClip }] })" >/dev/null
expect "带着字幕的那一条在列表里（检查自己的准备）" "!!$E.card(window.__beSaid)"
ab eval "$E.card(window.__beSaid).click()" >/dev/null
expect "文字稿在（检查自己的准备）" "$E.lines().length === 2"
ab eval "$E.lines()[1].querySelector('button').click()" >/dev/null
expect "没下到本机时点文字稿的一句：就在这里从那一秒放（防：打开浏览器；从头放）" \
  "$E.asked().get('t') === '72' && $E.asked().get('p') === '1' && $E.links().length === 0 || $E.frame()?.src"
ab eval "$pace.hold('mediaFiles'); $E.row(2).click()" >/dev/null
expect "在线放着时点没下的第 2 集：换过去、开始下，不接着在线放（防：放着的还是上一集）" \
  "$E.current() === '2' && !$E.frame() && !$E.note() && $E.row(2).dataset.state === 'pending' && $E.lines().length === 0"
ab eval "$E.row(1).click(); true" >/dev/null
expect "换回第 1 集：文字稿还是第 1 集的（防：文字稿和画面对不上）" "$E.current() === '1' && $E.lines().length === 2 && /第一集开头/.test($E.d('.vt-body').textContent)"
ab eval "Object.defineProperty(navigator, 'onLine', { configurable: true, get: () => window.__beOnline }); window.__beOnline = false; \
  $E.card(window.__beFew).click()" >/dev/null
expect "三集的那一条开着（检查自己的准备）" "$E.current() === '2' && $E.caption() === '第 2 集 · 在线播放'"
ab eval "$E.d('.vd-poster').click()" >/dev/null
expect "没联网时点封面：封面还在，写「联网后才能放」（防：黑着一块干等）" "!$E.frame() && $E.caption() === '第 2 集 · 联网后才能放' && $E.d('.vd-poster').dataset.tip === '再试一次'"
ab eval "window.__beOnline = true; $E.d('.vd-poster').click()" >/dev/null
expect "连上了再点：放起来（防：说过一回没联网就再也不试）" "$E.d('.vd-embed')?.dataset.phase === 'ready' && $E.asked().get('p') === '2'"
no_page_errors "哔哩哔哩从文字稿那一秒放、没联网"
fi
