# 网页检查：实况图（小红书这条线第 07 张；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S）。
# 图文详情里实况图的左上角一颗「实况」标（和右上角「2/5」同一种胶囊、离边一样远），不是实况图的没有。
# 指针停在标上：会动的那一段从头放（静音），盖在静图上；移开退回静图。点一下：从头带声音放，移开照放、放完退回。翻到别的那一张时停下。
# 会动的那一段是 checks/pages/clip.webm（shellHelpers.js 的 sampleClip，3 秒）：要看「移开就停」的几步先把它放慢到十分之一。
# 等页面跟上的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__lp = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const slide = (k) => $$('.detail-pane .detail-body:not(.detail-ghost) .note-slide')[k];
  const badge = (k) => slide(k)?.querySelector('.note-live-badge');
  const video = (k) => slide(k)?.querySelector('video.note-live');
  const box = (el) => el.getBoundingClientRect();
  const xy = (el) => { const r = box(el); return `${Math.round(r.left + r.width / 2)} ${Math.round(r.top + r.height / 2)}`; };
  // 第二张会动的那一段现在怎样：放没放、静没静音、盖没盖上（看得见）
  const now = () => { const v = video(1); return { paused: v.paused, muted: v.muted, on: v.dataset.on !== undefined, shown: getComputedStyle(v).opacity }; };
  const playing = (muted) => { const n = now(); return !n.paused && n.muted === muted && n.on && n.shown === '1'; };
  const still = () => { const n = now(); return n.paused && !n.on && n.shown === '0'; };
  const slow = () => { const v = video(1); v.defaultPlaybackRate = 0.1; v.playbackRate = 0.1; return true; };
  // 照后台的样子加一条小红书笔记：两张图，第二张是实况图（带会动的那一段）
  const add = (src) => {
    const base = F().items.find((one) => one.source === 'xhs' && !one.trashed);
    const pic = (k, w, h) => F().picture(k, w, h);
    const id = F().add({ authorHandle: base.author_handle, lead: '虚构的实况笔记', wire: {
      source: 'xhs', url: 'https://www.xiaohongshu.com/explore/6a0000000000000000000003', author_id: base.author_id, author_name: base.author_name,
      avatar: base.avatar, note_count: 2, stats: { likes: 120, replies: 0, reposts: null, views: null },
      media: [{ kind: 'image', width: 1080, height: 1440, thumb: pic(81, 1080, 1440) }] } });
    F().putNote({ id, text: '傍晚的海，第二张会动。', comments: [], video: null, backup: null, images: [
      { src: pic(81, 1080, 1440), width: 1080, height: 1440, file: '1.webp', state: 'done', live: null },
      { src: pic(82, 1080, 1440), width: 1080, height: 1440, file: '2.webp', state: 'done', live: { src, file: '3.mp4', state: 'done' } }] });
    window.__lpId = id;
    return id;
  };
  return { card, d, slide, badge, video, box, xy, now, playing, still, slow, add };
})();
window.__shell.sampleClip().then((src) => window.__lp.add(src));
true
JS
)" >/dev/null
P=window.__lp
expect "拿到了一小段能放的视频、存进来一条带实况图的笔记（检查自己的准备）" "typeof window.__lpId === 'number'"
expect "侧栏里小红书那一行出来了（检查自己的准备）" "!!$S.\$('.sb-nav [data-source=\"xhs\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"xhs\"]').click()" >/dev/null
expect "小红书的卡片墙里有这一条（检查自己的准备）" "!!$P.card(window.__lpId)"
ab eval "$P.card(window.__lpId).click()" >/dev/null
expect "点开是图文详情、两张图（检查自己的准备）" "!!$P.d('.note-detail') && !!$P.slide(1)"
check "第一张不是实况图：没有「实况」标、没有会动的那一段（防：张张都标实况）" "!$P.badge(0) && !$P.video(0)"
check "第二张有「实况」标，前面一个实况的圈；还没翻到它时 Tab 走不到（防：没标、键盘跳到看不见的那张上）" \
  "$P.badge(1)?.textContent === '实况' && !!$P.badge(1).querySelector('.icon') && $P.badge(1).tabIndex === -1"
ab press ArrowRight >/dev/null
expect "按 →：翻到第二张「2/2」，标能用 Tab 走到（检查自己的准备）" "$P.d('.note-count')?.textContent === '2/2' && $P.badge(1).tabIndex === 0"
expect "翻页停稳了（检查自己的准备）" "!$S.animating()"
check "「实况」在左上角，离边和右上角「2/2」离边一样远、一样高（防：贴边、和张数不齐）" \
  "(() => { const f = $P.box($P.d('.note-frame')), b = $P.box($P.badge(1)), c = $P.box($P.d('.note-count'));
    return Math.abs((b.left - f.left) - (f.right - c.right)) < 0.5 && Math.abs(b.top - c.top) < 0.5 && Math.abs(b.height - c.height) < 0.5; })()"
check "胶囊外面一圈也停得上、点得着（约 44 高；防：小胶囊难点中）" \
  "(() => { const b = $P.box($P.badge(1)); return document.elementFromPoint(b.left - 8, b.top + b.height / 2) === $P.badge(1)
    && document.elementFromPoint(b.left + b.width / 2, b.bottom + 8) === $P.badge(1); })()"
check "没停上去时静图露着，会动的那一段藏着、没在放（防：一打开就自己动、盖住静图）" "$P.still()"
check "会动的那一段点不着，点图照旧是看大图（防：盖上以后点图没反应）" \
  "(() => { const f = $P.box($P.d('.note-frame')); return getComputedStyle($P.video(1)).pointerEvents === 'none'
    && document.elementFromPoint(f.left + f.width / 2, f.top + f.height / 2)?.classList.contains('note-zoom'); })()"

ab eval "$P.slow()" >/dev/null
at=$(ab eval "$P.xy($P.badge(1))"); ab mouse move ${=at//\"/} >/dev/null
expect "指针停在标上：从头静音放起来，盖在静图上（防：停上去没反应、一下子出声）" "$P.playing(true)"
ab mouse move 1200 880 >/dev/null
expect "移开：停下、退回静图（防：移开了还在动）" "$P.still()"

at=$(ab eval "$P.xy($P.badge(1))"); ab mouse move ${=at//\"/} >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null
expect "点一下：从头带声音放（防：点了还是静音、点了没反应）" "$P.playing(false)"
ab mouse move 1200 880 >/dev/null
check "点了放的，移开照放（防：点了一挪鼠标就停）" "$P.playing(false)"
ab eval "(() => { const v = $P.video(1); v.playbackRate = 1; return true; })()" >/dev/null
expect "放完退回静图（防：停在最后一帧盖着静图）" "$P.still()"

at=$(ab eval "$P.xy($P.badge(1))"); ab mouse move ${=at//\"/} >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null
ab eval "$P.slow()" >/dev/null
expect "再点一下放起来（检查自己的准备）" "$P.playing(false)"
ab mouse move 1200 880 >/dev/null
ab press ArrowLeft >/dev/null
expect "翻回第一张：第二张会动的那一段停下、退回静图（防：翻走了还在后面放、出声）" "$P.d('.note-count')?.textContent === '1/2' && $P.still()"
