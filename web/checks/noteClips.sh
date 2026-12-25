# 网页检查：图文里夹着的视频的「视频文字」（Instagram这条线第 07 张；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S）。
# 四张：图、视频、没有声音的视频、视频。「收藏于哪天」下面一行，一段一颗胶囊，没有声音的写明、不给「转写」；
# 点卡片里的时间，轮播翻到那一段、从那一秒放。单独一段没有声音的视频，「文字稿」那里只写一句。
# 胶囊、卡片的各种样子和推文同一份（transcript 模块），在 transcribe.sh 里查；转得出字的单独一段视频在 xhsVideo.sh 里查。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__nc = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const d = (sel) => S.$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => S.$$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const box = (el) => el?.getBoundingClientRect();
  const card = (id) => S.$(`.list-pane [data-item-id="${id}"]`);
  const pic = (k, w, h, name) => ({ src: F().picture(k, w, h), width: w, height: h, file: name, state: 'remote' });
  const add = (lead, images, video) => {
    const id = F().add({ authorHandle: 'madeup_harbor', lead, wire: {
      source: 'ins', url: 'https://www.instagram.com/p/Dmadeup0007/', author_id: '50000000001',
      author_name: '编的港口', avatar: null, search_text: lead + (video ? '' : ' 先等雾散。'),
      note_count: images.length, stats: { likes: 3400, replies: 12, reposts: null, views: null },
      media: [{ kind: video ? 'video' : 'image', width: images[0].width, height: images[0].height, thumb: images[0].src }] } });
    F().putNote({ id, text: lead, images, ...(video && { video }), total: 1,
      comments: [{ name: '编的木匠', avatar: null, text: '早上真安静', time: '2026-12-20', self: false }] });
    return id;
  };
  const row = () => d('.item-info [data-row="video-text"]');
  const line = () => [...(row()?.querySelector('.vt')?.children ?? [])].filter((one) => !one.matches('.vt-card')).map((one) => one.textContent);
  const caps = () => [...(row()?.querySelectorAll('.vt-cap') ?? [])];
  const cap = (file) => caps().find((one) => one.dataset.file === file);
  const words = () => row()?.querySelector('.vt-card');
  const time = (text) => [...(words()?.querySelectorAll('.vt-at') ?? [])].find((one) => one.textContent === text);
  const lit = () => [...(words()?.querySelectorAll('.vt-seg[data-now] .vt-at') ?? [])].map((one) => one.textContent);
  const slide = (n) => dd('.note-slide')[n - 1];
  const video = (n) => slide(n)?.querySelector('video');
  const landed = (n) => d('.note-count')?.textContent === `${n}/4` && !S.animating() && Math.abs(box(slide(n)).left - box(d('.note-frame')).left) < 0.6;
  // 图那一块在眼前：没被滚到窗口外面去，框里也没被横着带歪
  const seen = () => { const m = box(d('.note-media')), p = box(d('.note-detail').closest('.scroller'));
    return m.bottom > p.top + 100 && m.top < p.bottom - 100 && d('.note-frame').scrollLeft === 0; };
  return { d, dd, box, card, pic, add, row, line, caps, cap, words, time, lit, slide, video, landed, seen };
})();
// 脚本点的，浏览器不让出声的视频放；那一小段又只有三秒：静音、循环、慢慢放
(() => { const play = HTMLMediaElement.prototype.play;
  HTMLMediaElement.prototype.play = function () { this.muted = true; this.loop = true; this.playbackRate = 0.25; return play.call(this); }; })();
window.__fakeShell.video.transcribe.segments = [{ start: 0, end: 1, text: '船都还没出港。' },
  { start: 1, end: 2, text: '先等雾散。' }, { start: 2, end: 2.8, text: '走吧。' }];
window.__shell.sampleClip().then((src) => {
  const N = window.__nc;
  const clip = (k, name, file, more) => ({ ...N.pic(k, 720, 900, name), video: { src, width: 720, height: 900, file, state: 'remote', ...more } });
  window.__ncMute = N.add('没有声音的那一段', [N.pic(75, 720, 1280, '1.webp')], { src, width: 720, height: 1280, file: '2.mp4', state: 'remote', silent: true });
  window.__ncId = N.add('港口的清晨', [N.pic(71, 1080, 1350, '1.webp'), clip(72, '2.webp', '5.mp4'),
    clip(73, '3.webp', '6.mp4', { silent: true }), clip(74, '4.webp', '7.mp4')]);
});
true
JS
)" >/dev/null
N=window.__nc
plan=window.__fakeShell.video.transcribe
expect "拿到了一小段能放的视频、存进来两条（检查自己的准备）" "typeof window.__ncId === 'number' && !!$S.\$('.sb-nav [data-source=\"ins\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"ins\"]').click()" >/dev/null
expect "卡片墙里有这一条（检查自己的准备）" "!!$N.card(window.__ncId)"
ab eval "$N.card(window.__ncId).click()" >/dev/null
expect "没设好转文字的服务：「收藏于哪天」下面、评论上面一行「视频文字」，写差什么、带「打开设置」；没有声音的那段照样写明（防：夹着的视频看不出能转文字）" \
  "$N.row()?.querySelector('.item-info-k')?.textContent === '视频文字' \
   && JSON.stringify($N.line()) === JSON.stringify(['视频 2 没有声音', '请先在设置中选择识别方式', '打开设置']) \
   && !!($N.d('.note-meta')?.compareDocumentPosition($N.row()) & Node.DOCUMENT_POSITION_FOLLOWING) \
   && !!($N.row().compareDocumentPosition($N.d('.note-cmts')) & Node.DOCUMENT_POSITION_FOLLOWING) || JSON.stringify($N.line())"
ab eval "Object.assign(window.__fakeShell.settings.transcribe, { engine: 'online', url: 'https://api.openai.com/v1', model: 'whisper-1', key: 'sk-good' }); \
  $N.card(window.__ncMute).click(); true" >/dev/null
expect "单独一段没有声音的视频：「文字稿」下面只写「视频中没有声音」，没有「转写」、没有「打开设置」（防：给一颗转一回败一回的按钮）" \
  "(() => { const one = $N.d('.note-trans .vt-body'); return one?.querySelector('h2')?.textContent === '文字稿' \
    && one.querySelector('.vt-note')?.textContent === '视频中没有声音' && !one.querySelector('.button') && !$N.row(); })()"
ab eval "$N.card(window.__ncId).click()" >/dev/null
expect "设好了再打开：第一、三段各一颗「转写」，中间写「视频 2 没有声音」，号照三段一起数（防：跳过没声音的，后面的号对不上 内容.md）" \
  "JSON.stringify($N.line()) === JSON.stringify(['视频 1 · 转写', '视频 2 没有声音', '视频 3 · 转写']) && $N.landed(1) || JSON.stringify($N.line())"
check "这一行离上面 16，字和胶囊的中线在一条线上（防：写着没有声音的那句比两边的胶囊高一截）" \
  "(() => { const mid = (el) => { const b = $N.box(el); return b.top + b.height / 2; }; const [a, b, c] = $N.row().querySelector('.vt').children;
    return Math.abs($N.box($N.d('.item-info')).top - $N.box($N.d('.note-meta')).bottom - 16) < 0.6
      && Math.abs(mid(a) - mid(b)) < 0.6 && Math.abs(mid(c) - mid(b)) < 0.6
      || JSON.stringify([mid(a), mid(b), mid(c), $N.box($N.d('.item-info')).top - $N.box($N.d('.note-meta')).bottom]); })()"
ab eval "$N.cap('7.mp4').click()" >/dev/null
expect "点「视频 3 · 转写」：叫后台转的是 7.mp4，转好了写「视频 3」（防：转成了别的那段）" \
  "JSON.stringify($plan.asked.at(-1)) === JSON.stringify({ id: window.__ncId, file: '7.mp4' }) && $N.cap('7.mp4')?.textContent === '视频 3'"
ab eval "$N.cap('7.mp4').click()" >/dev/null
expect "点「视频 3」：下面展开卡片，三句都在；那段视频还没翻到，没去要它" "$N.words()?.querySelectorAll('.vt-seg').length === 3 && !$N.video(4)"
ab eval "$N.time('00:01').click()" >/dev/null
expect "点「00:01」：翻到第四张、从第 1 秒放起来，图那一块在眼前，整排没歪（防：点了没反应；翻过去了从头放；画面停在两张中间）" \
  "$N.landed(4) && $N.video(4) && !$N.video(4).paused && $N.video(4).currentTime >= 1 && $N.seen() \
   || JSON.stringify([$N.d('.note-count')?.textContent, $N.video(4)?.paused, $N.video(4)?.currentTime])"
expect "正说着的那一句亮，只亮一句（防：放着视频，文字稿不跟着亮）" "$N.lit().length === 1"
ab eval "$N.time('00:02').click()" >/dev/null
expect "正放着再点「00:02」：跳过去接着放，亮的换成那一句" "!$N.video(4).paused && $N.video(4).currentTime >= 2 && JSON.stringify($N.lit()) === JSON.stringify(['00:02'])"
ab eval "$N.cap('5.mp4').click()" >/dev/null
expect "再转第一段（检查自己的准备）" "$N.cap('5.mp4')?.textContent === '视频 1'"
ab eval "$N.cap('5.mp4').click()" >/dev/null
expect "换成第一段的卡片（检查自己的准备）" "$N.words()?.getAttribute('aria-label')?.includes('视频 1') || $N.words()?.textContent.includes('视频 1')"
ab eval "$N.time('00:01').click()" >/dev/null
expect "从第四张翻回第二张放第一段，第四张停下（防：两段一起响）" \
  "$N.landed(2) && !$N.video(2).paused && $N.video(2).currentTime >= 1 && $N.video(4).paused && $N.seen()"

# —— 铺满、左右排：左边图不动，右边那一栏里照样能点
ab eval "$S.fullKey()" >/dev/null
expect "铺满了左右排，这一行在右边那一栏里、不出栏（防：胶囊挤出去）" \
  "$S.detail() === 'full' && $N.d('.note-detail').hasAttribute('data-side') && !$S.animating() \
   && $N.box($N.row()).left >= $N.box($N.d('.note-side')).left - 0.6 && $N.box($N.row()).right <= $N.box($N.d('.note-side')).right + 0.6"
ab eval "$S.fullKey()" >/dev/null
expect "回到分栏（检查自己的准备）" "$S.detail() !== 'full'"

# —— 很窄
ab set viewport 520 700 >/dev/null
expect "很窄的窗口：这一行不出边、不撑宽这一页（防：详情能左右拖）" \
  "(() => { const page = $N.d('.note-detail').closest('.scroller'), right = $N.box($N.d('.note-detail')).right;
    return page.scrollWidth <= page.clientWidth && [...$N.row().querySelector('.vt').children].every((one) => $N.box(one).right <= right + 0.6); })()"
ab set viewport 1440 900 >/dev/null
# —— 从搜索结果点开（⌘F 搜这一栏）：词在夹着的视频的文字稿里
# 先换到另一条：同一回打开里自己点过胶囊的，不再替他展开
ab eval "$N.card(window.__ncMute).click()" >/dev/null
expect "换到另一条（检查自己的准备）" "!!$N.d('.note-trans') && !$N.row()"
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyF', key: 'f', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "搜索面板开了（检查自己的准备）" "!!$S.\$('.search-panel .search-input') && !$S.animating()"
ab eval "(() => { const el = $S.\$('.search-panel .search-input');
  Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, '先等雾散');
  el.dispatchEvent(new Event('input', { bubbles: true })); return true; })()" >/dev/null
ab eval "$S.\$('.search-panel .search-input') \
  .dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', bubbles: true, cancelable: true }))" >/dev/null
expect "搜到这一条（检查自己的准备）" "$S.title().startsWith('搜索') && !!$N.card(window.__ncId) && !$S.animating()"
ab eval "$N.card(window.__ncId).click()" >/dev/null
expect "从搜索结果点开：有这个词的那张文字稿自己展开（防：搜到了，点开却看不见词在哪）" "!!$N.words() && $N.words().textContent.includes('先等雾散')"
no_page_errors "图文里夹着的视频的文字"
