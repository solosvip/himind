# 网页检查：多张图里夹着视频的图文（Instagram这条线第 03 张；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S）。
# 图、视频、图三张：翻到视频才去要它，点了在那一格里放，翻走就停、翻回来接着；看大图只翻图；下载、放不出来都照这一段视频自己的。
# 没下载、原地址过了期的图和视频写「未下载，原地址已失效」，第一张图还在（第 04 张）。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__mx = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => $$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const box = (el) => el?.getBoundingClientRect();
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const pic = (k, w, h, name) => ({ src: F().picture(k, w, h), width: w, height: h, file: name, state: 'remote' });
  // 照后台的样子加一条：图、视频、图；视频在最后面编号（4.mp4），它那张图是封面
  const add = (src, lead, state = 'remote') => {
    const clip = { ...pic(72, 720, 900, '2.webp'), video: { src, width: 720, height: 900, file: '4.mp4', state } };
    const images = [pic(71, 1080, 1350, '1.webp'), clip, { ...pic(73, 1080, 1080, '3.webp'), state }];
    const id = F().add({ authorHandle: 'madeup_harbor', lead, wire: {
      source: 'ins', url: 'https://www.instagram.com/p/Dmadeup0001/', author_id: '50000000001', author_name: '编的港口', avatar: null,
      note_count: 3, stats: { likes: 3400, replies: 12, reposts: null, views: null },
      media: [{ kind: 'image', width: 1080, height: 1350, thumb: images[0].src }] } });
    F().putNote({ id, text: lead, images, comments: [], total: null });
    return id;
  };
  const slide = (n) => dd('.note-slide')[n - 1];
  const video = () => slide(2)?.querySelector('video');
  const count = () => d('.note-count')?.textContent;
  // 停稳了：眼前那一张正好占满框
  const landed = (n) => count() === `${n}/3` && !S.animating() && Math.abs(box(slide(n)).left - box(d('.note-frame')).left) < 0.6;
  const rows = () => [...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')];
  const names = () => rows().map((one) => one.querySelector('.menu-name')?.textContent);
  const item = (label) => rows().find((one) => one.querySelector('.menu-name')?.textContent === label);
  const asked = () => JSON.stringify(F().mediaFiles.asked.filter((one) => one.path === '/v1/media/download').at(-1));
  // 键按给焦点在的那个（没有就是整页）
  const key = (name) => (document.activeElement ?? document.body)
    .dispatchEvent(new KeyboardEvent('keydown', { code: name, key: name, bubbles: true, cancelable: true }));
  return { d, dd, box, card, add, slide, video, count, landed, names, item, asked, key };
})();
window.__shell.sampleClip().then((src) => {
  window.__mxGone = window.__mx.add(`${src}-gone`, '没下载、过了几天的那一条', 'gone');
  window.__mxId = window.__mx.add(src, '港口的清晨');
});
true
JS
)" >/dev/null
M=window.__mx
expect "拿到了一小段能放的视频、存进来两条（检查自己的准备）" "typeof window.__mxId === 'number' && !!$S.\$('.sb-nav [data-source=\"ins\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"ins\"]').click()" >/dev/null
expect "卡片墙里有这一条，写着 1/3（检查自己的准备）" "$M.card(window.__mxId)?.textContent.includes('1/3')"
ab eval "$M.card(window.__mxId).click()" >/dev/null
expect "点开是第一张图；视频那一张还没翻到，只有封面和播放圆，没去要视频（防：十段视频的一条，一打开就下十份）" \
  "$M.landed(1) && !$M.video() && !!$M.slide(2).querySelector('.player-poster img') && !!$M.slide(2).querySelector('.player-start-mark')
    && $M.slide(2).firstElementChild.inert"
ab eval "$M.key('ArrowRight')" >/dev/null
expect "按 → 翻到视频：框照它的比例，封面占满，整格点了是放，不是看大图（防：夹着的视频只剩一张不会动的图）" \
  "(() => { if (!$M.landed(2) || !$M.video() || $M.slide(2).querySelector('.note-zoom') || $M.slide(2).firstElementChild.inert) return false;
    const frame = $M.box($M.d('.note-frame')), player = $M.box($M.slide(2).querySelector('.player'));
    return Math.abs(frame.width / frame.height - 0.8) < 0.01 && Math.abs(player.height - frame.height) < 0.6 \
  && Math.abs(player.width - frame.width) < 0.6; })()"

# —— 真点一下放起来（脚本点的，浏览器不让出声的视频放）。那一小段很短：静音、循环着放，好慢慢看
ab eval "$M.video().muted = true; $M.video().loop = true; true" >/dev/null
ab click ".detail-pane .detail-body:not(.detail-ghost) .note-slide-video:not([inert]) .player-start" >/dev/null
expect "点画面：就在那一格里放起来" "!$M.video().paused && $M.video().currentTime > 0 && $M.landed(2)"
ab eval "$M.key('ArrowRight')" >/dev/null
check "放起来以后焦点在视频上，← → 归它退进，不翻页（防：想快进，翻到下一张去了）" "$M.count() === '2/3'"
# 刚才那一下「进 5 秒」把这一小段推到了尾巴、循环绕回开头：停到半秒、慢慢放，翻走时不在绕的那一下
ab eval "$M.video().playbackRate = 0.25; $M.video().currentTime = 0.5; true" >/dev/null
expect "接着从半秒放（检查自己的准备）" "!$M.video().paused && !$M.video().seeking && $M.video().currentTime >= 0.5"
ab hover ".detail-pane .detail-body:not(.detail-ghost) .note-frame" >/dev/null
ab click ".detail-pane .detail-body:not(.detail-ghost) .note-nav[data-side=right]" >/dev/null
expect "点右边的箭头翻走：视频停下、焦点不留在它上面（防：翻过去了还在响；按空格又响起来）" \
  "$M.landed(3) && $M.video().paused && !$M.video().seeking && !$M.slide(2).contains(document.activeElement)"
ab eval "window.__mxAt = $M.video().currentTime; $M.key('ArrowLeft')" >/dev/null
expect "翻回来：停在刚才放到的地方，不自己响（防：每翻一回从头来）" \
  "$M.landed(2) && $M.video().paused && window.__mxAt > 0 && Math.abs($M.video().currentTime - window.__mxAt) < 0.3 \
    && !$M.slide(2).querySelector('.player-poster') || JSON.stringify([$M.count(), $M.video().paused, window.__mxAt, $M.video().currentTime])"

# —— 「⋯」：下的是这一段
ab eval "$M.slide(2).querySelector('.player-more').click()" >/dev/null
expect "「⋯」里能下载、导出这一段（防：夹着的视频没处下）" "$M.names().includes('下载视频') && $M.names().includes('导出视频')"
ab eval "$M.item('下载视频').click()" >/dev/null
expect "点「下载视频」：叫后台下的是这一条的 4.mp4（防：下成了封面）" \
  "$M.asked() === JSON.stringify({ path: '/v1/media/download', ids: [window.__mxId], file: '4.mp4' })"

# —— 看大图
ab eval "$M.d('.note-nav[data-side=right]').click()" >/dev/null
expect "翻到第三张（检查自己的准备）" "$M.landed(3)"
ab eval "$M.slide(3).querySelector('.note-zoom').click()" >/dev/null
expect "看大图里只有两张图，打开的就是点的那张（防：视频也算一张，点第三张出来的是封面）" \
  "(() => { const q = $S.\$('.qv:not([data-leaving])'); return !!q && q.querySelector('.qv-count')?.textContent.replace(/\\s/g, '') === '2/2'
    && [...q.querySelectorAll('img')].some((one) => one.src === $M.slide(3).querySelector('img').src) || q?.textContent; })()"
ab eval "document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { code: 'Escape', key: 'Escape', bubbles: true, cancelable: true }))" >/dev/null
expect "关掉看大图（检查自己的准备）" "!$S.\$('.qv')"

# —— 铺满、左右排：小点压在图的下沿，视频放起来让到播放条上面
ab eval "$S.fullKey()" >/dev/null
expect "铺满了左右排（检查自己的准备）" "$S.detail() === 'full' && $M.d('.note-detail').hasAttribute('data-side') && !$S.animating()"
ab eval "$M.key('ArrowLeft')" >/dev/null
expect "翻到视频，播放条在它的下沿以内，小点在播放条上面、不叠（防：小点压在进度条上，拖不准）" \
  "(() => { if (!$M.landed(2)) return false;
    const bar = $M.box($M.slide(2).querySelector('.player-bar')), dots = $M.box($M.d('.note-dots > i')), frame = $M.box($M.d('.note-frame'));
    return bar.bottom <= frame.bottom && dots.bottom <= bar.top - 2 || JSON.stringify([bar.top, dots.bottom, frame.bottom]); })()"
ab eval "$S.fullKey()" >/dev/null
expect "回到分栏（检查自己的准备）" "$S.detail() !== 'full'"

# —— 很窄
ab set viewport 520 700 >/dev/null
expect "很窄的窗口：视频整个露在一屏里，照比例收窄、居中，播放条不出框（防：竖的铺满宽高过一屏，播放条压在底下那一条后面）" \
  "(() => { const frame = $M.box($M.d('.note-frame')), bar = $M.box($M.slide(2).querySelector('.player-bar')), page = $M.box($M.d('.note-detail'));
    const bottom = $M.box($M.d('.note-detail').closest('.scroller')).bottom, sides = [frame.left - page.left, page.right - frame.right];
    return $M.landed(2) && frame.bottom <= bottom - 20 && Math.abs(frame.width / frame.height - 0.8) < 0.01 && sides[0] > 0 \
  && Math.abs(sides[0] - sides[1]) < 0.6
      && bar.left >= frame.left && bar.right <= frame.right && bar.bottom <= frame.bottom || JSON.stringify([frame, bar, bottom, sides]); })()"
ab eval "$M.key('ArrowLeft'); document.activeElement.blur?.(); $M.key('ArrowLeft')" >/dev/null
expect "翻回图：又铺满这一栏的宽（防：图也跟着收窄了）" \
  "$M.landed(1) && Math.abs($M.box($M.d('.note-frame')).width - $M.box($M.d('.note-detail')).width) < 0.6"
ab set viewport 1440 900 >/dev/null

expect "窗口宽回来，墙又在旁边（检查自己的准备）" "!!$M.card(window.__mxGone)"
ab eval "$M.card(window.__mxGone).click()" >/dev/null
expect "换到没下载、过了几天的那一条：第一张图还在" \
  "$M.landed(1) && $M.d('.note-detail').textContent.includes('没下载、过了几天') && $M.slide(1).querySelector('img').naturalWidth > 0"
ab eval "$M.key('ArrowRight')" >/dev/null
expect "视频那一格写「未下载，原地址已失效」（防：一颗点了没反应的播放圆；写成原视频已不可访问，看不出是自己没下载）" \
  "$M.landed(2) && $M.slide(2).textContent.includes('未下载，原地址已失效') && !$M.video()"
ab eval "$M.key('ArrowRight')" >/dev/null
expect "图也一样写，不再去要那个过期的地址（防：每翻一回都白要一趟）" \
  "$M.landed(3) && $M.slide(3).textContent === '未下载，原地址已失效' && !$M.slide(3).querySelector('img')"
ab eval "$M.slide(3).querySelector('.note-zoom').click()" >/dev/null
expect "看大图里也这么写，导出的按钮灰掉" \
  "$S.\$('.qv:not([data-leaving]) .qv-lost')?.textContent === '未下载，原地址已失效' && $S.\$('.qv [data-act=export]').disabled"
ab eval "document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { code: 'Escape', key: 'Escape', bubbles: true, cancelable: true }))" >/dev/null
expect "关掉看大图" "!$S.\$('.qv')"
no_page_errors "多张图里夹着视频的图文"
