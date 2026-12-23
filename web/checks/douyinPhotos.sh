# 网页检查：抖音的图文作品（抖音这条线第 06 张；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S）。
# 后台那一行写几张图（note_count）、配图是第一张图，不写时长；抖音的视频卡片墙里照视频卡片画，左上角「1/3」，不浮播放圆、没有时长；
# 点开是图文详情（图在上、字在下，一次翻一张，翻页点是抖音红），图和字跟后台要（/v1/items/note）。抖音的视频照旧点开是视频详情。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__dp = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => $$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const kind = () => $('.detail-pane')?.dataset.kind ?? '';
  const dot = () => { const on = d('.note-dots > i[data-on]'); return on ? getComputedStyle(on).backgroundColor : ''; };
  const box = (el) => el?.getBoundingClientRect();
  // 旁边那条抖音视频（假外框原有的；加进来的图文作品排在最前、写着几张图，不算）
  const base = () => F().items.find((one) => one.source === 'douyin' && !one.trashed && one.note_count === undefined);
  // 照后台的样子加一条抖音图文作品：一行只写几张图、配图是第一张（列表缩略图），不写时长；详情给三张图、文字
  const add = () => {
    const one = base(), pic = (k, w, h) => F().picture(k, w, h);
    const id = F().add({ authorHandle: one.author_handle, lead: '虚构的周末书店', wire: {
      source: 'douyin', url: 'https://www.douyin.com/note/7700000000000000101', author_id: one.author_id, author_name: one.author_name,
      avatar: one.avatar, note_count: 3, stats: { likes: 34000, replies: 2, reposts: 55, views: null },
      media: [{ kind: 'image', width: 2560, height: 1440, thumb: pic(95, 2560, 1440) }] } });
    F().putNote({ id, text: '三家小店，一家比一家安静\n第二行 #书店', comments: [], images: [
      { src: pic(95, 2560, 1440), width: 2560, height: 1440, file: '1.webp', state: 'done' },
      { src: pic(96, 1080, 1440), width: 1080, height: 1440, file: '2.webp', state: 'done' },
      { src: pic(97, 1080, 1440), width: 1080, height: 1440, file: '3.webp', state: 'done' }] });
    return id;
  };
  return { card, d, dd, kind, dot, box, base, add };
})();
JS
)" >/dev/null
P=window.__dp

photo=$(ab eval "$P.add()")
# 侧栏照后台回的各来源条数列来源，条数是开页以后另外问回来的：先等它露出来再点（待定第 174 张：没等，CI 里扑过空）
expect "侧栏里有抖音那一行（检查自己的准备）" "!!$S.\$('.sb-nav [data-source=\"douyin\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"douyin\"]').click()" >/dev/null
expect "抖音的卡片墙里有这一条图文作品，旁边有一条视频（检查自己的准备）" "!!$P.card($photo) && !!$P.card($P.base().id) && $P.base().id !== $photo"
check "图文作品的卡片左上角写「1/3」，不浮播放圆、没有时长（防：当成视频画、看不出是几张图）" \
  "$P.card($photo).querySelector('.card-img .card-count')?.textContent === '1/3' \
  && !$P.card($photo).querySelector('.card-play') && !$P.card($photo).querySelector('.card-dur')"
check "封面是第一张图，标题照那一行写（防：封面空着）" \
  "!!$P.card($photo).querySelector('.card-img img')?.getAttribute('src') \
  && $P.card($photo).querySelector('.card-title').textContent === '虚构的周末书店'"
check "和旁边的视频卡片一样宽、封面一样高（竖的 3:4，横图裁进去；防：照图的比例撑高、卡片墙参差）" \
  "(() => { const a = $P.box($P.card($photo).querySelector('.card-img')), b = $P.box($P.card($P.base().id).querySelector('.card-img')); \
  return Math.abs(a.width - b.width) < 0.5 && Math.abs(a.height - b.height) < 0.5 && Math.abs(a.height / a.width - 4 / 3) < 0.01; })()"
check "视频卡片照旧：浮播放圆、没有「1/N」（防：图文的角标串到视频上）" \
  "!!$P.card($P.base().id).querySelector('.card-play') && !$P.card($P.base().id).querySelector('.card-count')"

ab eval "$P.card($photo).click()" >/dev/null
expect "点开是图文详情，不是视频详情（防：抖音整个来源都当视频，打开一个放不了的播放器）" \
  "!!$P.d('.note-detail') && !$P.d('.video-detail') && $P.kind() === 'media'"
expect "图是后台给的三张、停在第一张「1/3」（防：只画列表那一张缩略图）" "$P.dd('.note-slide').length === 3 && $P.d('.note-count')?.textContent === '1/3'"
check "标题照那一行写，文字照原样分行（防：标题空着、字挤成一行）" \
  "$P.d('.note-title')?.textContent === '虚构的周末书店' && $P.d('.note-text')?.textContent === '三家小店，一家比一家安静\n第二行 #书店'"
check "翻页点亮着的那一颗是抖音红（防：照小红书的红）" "$P.dot() === 'rgb(254, 44, 85)'"
ab press ArrowRight >/dev/null
expect "按 →：翻到第二张「2/3」" "$P.d('.note-count')?.textContent === '2/3'"

ab eval "$P.card($P.base().id).click()" >/dev/null
expect "抖音的视频照旧点开是视频详情（防：改了图文把视频也带过去）" "!!$P.d('.video-detail') && !$P.d('.note-detail')"
