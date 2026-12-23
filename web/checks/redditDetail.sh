# 网页检查：Reddit 帖子的详情（Reddit这条线第 02 张，样子照第 01 张用户在问答台选的 A；browserCheck.sh 拼进来跑，自己开页、用 open_shell 和 $S）。
# 新原型的 Reddit 帖子点开，假外框照后台的样子回详情（prototypeReddit.ts）：原帖是 Markdown，评论一层层、楼主回的标出来、有一条写着页面上没展开的还有几条。
# 看：侧栏里有 Reddit；详情 detail-page-w 那么宽（问答台 cf88 选的「宽一点」）；作者、版块、大标题、帖子标签、原帖的排法、数字那一行；
# 评论一层层往里缩、连线、楼主、没展开的那一句、赞数；翻译（帖子一回、评论各自点、评论区「全部翻译」）；删一条评论，回它的挪到最外层（和后台一样）；
# 一张图照推文那样排、几张图一次翻一张、翻页点是 Reddit 的橙；视频帖的视频和文字稿；链接帖下面那一行网址。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__rd = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$;
  const idOf = (start) => F().items.find((one) => one.source === 'reddit' && one.lead.startsWith(start))?.id ?? 0;
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => [...document.querySelectorAll(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`)];
  const page = () => d('.reddit-detail');
  const w = (sel) => Math.round($(sel).getBoundingClientRect().width);
  // 第几条评论（照页面先后从 1 数）：那一行、它那一块、它下面一层
  const row = (id, n) => d(`.rdc-row[data-post-id="c${id}x${n}"]`);
  const box = (id, n) => row(id, n)?.closest('.rdc') ?? null;
  const kids = (id, n) => box(id, n)?.querySelector(':scope > .rdc-kids') ?? null;
  const text = (id, n) => row(id, n)?.querySelector('.rdc-text .md-body')?.textContent.trim() ?? null;
  const tops = () => dd('.rdc-list > .rdc > .rdc-row').map((one) => one.dataset.postId);
  const opened = () => F().sent.filter((m) => m.type === 'open').at(-1)?.url ?? null;
  // 令牌算出来是什么颜色（和页面上量的同一种写法才比得了）：放进详情里量
  const paint = (token) => {
    const probe = document.createElement('i');
    probe.style.color = `var(${token})`;
    page().append(probe);
    const color = getComputedStyle(probe).color;
    probe.remove();
    return color;
  };
  // 照后台的样子换掉一篇的详情：媒体、reddit 一项另给
  const swap = (id, media, reddit) => {
    const it = F().items.find((one) => one.id === id);
    F().setDetail(id, { id, source: 'reddit', url: it.url, saved_at: it.saved_at, file: `/Users/me/himind资料库/收藏/Reddit/@${it.author_handle}/内容.md`,
      root: { id: `p${id}`, url: it.url, author_handle: it.author_handle, author_name: it.author_name, text: '', published_at: it.published_at,
        stats: { likes: 10, replies: 0 }, media, quote: [], translatable: true,
        article: { title: it.lead, blocks: [{ kind: 'markdown', text: 'A short post.' }] },
        reddit: { board: 'r/macapps', flair: null, upvote_ratio: 0.5, ...reddit } },
      thread: [], comments: [] });
  };
  return { idOf, card, d, dd, page, w, row, box, kids, text, tops, opened, paint, swap };
})();
true
JS
)" >/dev/null
R=window.__rd
expect "侧栏里有 Reddit 那一行（防：Reddit 还藏着，存了也看不到）" "!!$S.\$('.sb-nav [data-source=\"reddit\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"reddit\"]').click()" >/dev/null
ab eval "window.__rdText = $R.idOf('Running a 2B'); window.__rdImage = $R.idOf('Golden hour');
  window.__rdMore = $R.idOf('Year one'); window.__rdMany = $R.idOf('Small Mac apps'); true" >/dev/null
expect "列表里有这四篇（检查自己的准备）" "[window.__rdText, window.__rdImage, window.__rdMore, window.__rdMany].every((id) => id > 0 && !!$R.card(id))"
ab eval "$R.card(window.__rdText).click()" >/dev/null
expect "点开是帖子的详情，不是 AI 的阅读页（防：Reddit 还走文章阅读页，原帖和评论都看不到）" "!!$R.page() && !$R.d('.reading') && !!$R.d('.rdc-list')"
check "1440 宽：侧栏、列表、详情三栏都在，详情正好 detail-page-w、列表不比 list-page-min-w 窄（防：详情照推文那么窄，问答台定的「宽一点」没做）" \
  "$S.\$('.win').dataset.sidebar === 'open' && $S.\$('.win').dataset.detail === 'split' && $R.w('.detail-pane') === $S.px('--detail-page-w') \
   && $R.w('.list-pane') >= $S.px('--list-page-min-w')"
check "作者那一行：作者、版块、收藏于哪天、约几分钟读完（防：版块没写，看不出是哪个版的帖子）" \
  "(() => { const t = $R.d('.rd-meta').textContent;
     return t.includes('llama_dad') && t.includes('r/LocalLLaMA') && t.includes('收藏于') && t.includes('约 1 分钟读完'); })()"
check "大标题是帖子的标题，帖子标签是一颗标签胶囊那么高的灰胶囊（防：标签当正文的一段画）" \
  "$R.d('h1.rd-title').textContent === 'Running a 2B embedding model on an 8GB MacBook Air — my setup' \
   && ['Discussion', 'Tutorial | Guide', 'Resources', 'Question | Help'].includes($R.d('.rdd-flair')?.textContent) \
   && Math.round($R.d('.rdd-flair').getBoundingClientRect().height) === $S.px('--h-tag')"
check "原帖照 Markdown 排：加粗、三项的列表、引用（防：星号、横杠原样露出来）" \
  "$R.d('.rdd-body b')?.textContent === 'Short version: it works' && $R.dd('.rdd-body li').length === 3 \
   && !!$R.d('.rdd-body blockquote')?.textContent.includes('Slow is fine') \
   && !$R.d('.rdd-body').textContent.includes('**')"
check "数字那一行：发帖那天 · 1,820 赞 · 95% 赞同 · 214 评论，数字加粗（防：赞同比例没写；数字和字一样细）" \
  "$R.dd('.rdd-stats .counts-part').length === 4 && [...$R.d('.rdd-stats').querySelectorAll('b')].map((b) => b.textContent).join('|') === '1,820|95%|214' \
   && $R.d('.rdd-stats').textContent.includes('赞同')"
check "评论区顶上写「共 6 条」：一层层的回复都算（防：只数最外层）" "$R.d('.replies-n')?.textContent === '共 6 条'"
check "一层层往里缩：回第一条的在它下面一层，再回的再往里一层；每层往右挪 头像一半 + sp-16（防：回复和被回的排成平的，看不出谁回谁）" \
  "(() => { const id = window.__rdText, a = (n) => $R.row(id, n).querySelector('.tw-avatar').getBoundingClientRect().left;
     const step = $S.px('--avatar-md') / 2 + $S.px('--sp-16');
     return $R.kids(id, 1)?.contains($R.row(id, 2)) && $R.kids(id, 2)?.contains($R.row(id, 3))
       && Math.abs(a(2) - a(1) - step) <= 0.5 && Math.abs(a(3) - a(2) - step) <= 0.5; })()"
check "有回复的那条从头像下面拉一条细竖线，在头像正中（防：缩进了但没有线，几层一深就对不上谁回谁）" \
  "(() => { const id = window.__rdText, s = getComputedStyle($R.box(id, 1), '::after'), av = $R.row(id, 1).querySelector('.tw-avatar').getBoundingClientRect();
     const left = $R.box(id, 1).getBoundingClientRect().left + parseFloat(s.left) + parseFloat(s.width) / 2;
     return s.content !== 'none' && s.backgroundColor === $R.paint('--c-reddit-line') && Math.abs(left - (av.left + av.width / 2)) <= 0.5
       && getComputedStyle($R.box(id, 4), '::after').content === 'none'; })()"
check "楼主回的两条标「楼主」，别人的不标；名字后面不另写 @账号（防：分不出哪条是楼主说的；Reddit 名字写两遍）" \
  "(() => { const id = window.__rdText, badge = (n) => $R.row(id, n).querySelector('.self-badge')?.textContent ?? null;
     return badge(2) === '楼主' && badge(6) === '楼主' && badge(1) === null && badge(3) === null
       && !$R.row(id, 1).querySelector('.tw-meta').textContent.includes('@'); })()"
check "页面上没展开的回复写一句「还有 3 条回复，存的时候页面上没展开」，在那一条下面（防：以为评论存漏了）" \
  "$R.kids(window.__rdText, 3)?.querySelector(':scope > .rdc-more')?.textContent === '还有 3 条回复，存的时候页面上没展开'"
check "每条评论下面是赞数，前面是朝上的箭头（防：Reddit 的赞画成推文的心）" \
  "$R.row(window.__rdText, 1).querySelector('.reply-like')?.textContent === '312' && !!$R.row(window.__rdText, 1).querySelector('.reply-like svg')"

# —— 翻译：帖子的标题和原帖一回，评论各自点
ab eval "window.__fakeShell.ai.uses = { translate: 'm00000001' }; $R.d('.reddit-detail > .td-translate button').click(); true" >/dev/null
expect "点帖子下面的「翻译」：大标题和原帖换成译文，评论不动（防：只翻了标题；评论跟着一起翻，问了一大回）" \
  "$R.d('h1.rd-title').textContent.startsWith('译文：Running a 2B') && $R.d('.rdd-body p')?.textContent.startsWith('译文：') \
   && $R.text(window.__rdText, 1).startsWith('Which quantization')"
ab eval "$R.row(window.__rdText, 1).querySelector('.td-translate button').click(); true" >/dev/null
expect "点第一条评论下面的「翻译」：只这一条换成译文（防：评论翻不了）" \
  "$R.text(window.__rdText, 1).startsWith('译文：Which quantization') && $R.text(window.__rdText, 4).startsWith('Saving this')"

# —— 评论区「全部翻译」（Reddit这条线第 09 张）：还有没翻的外文评论时在顶上，点了一起翻完
check "评论区顶上是「全部翻译」「仅保留楼主」和「⋯」（防：Reddit 的评论只能一条条点；照推文写「仅保留作者本人」）" \
  "JSON.stringify($R.dd('.replies-acts button').map((b) => b.getAttribute('aria-label') ?? b.textContent)) === JSON.stringify(['全部翻译', '仅保留楼主', '评论区的更多操作'])"
ab eval "$R.d('.replies-translate').click(); true" >/dev/null
expect "点「全部翻译」：外文评论都换成译文，按钮变「全部显示原文」（防：点了只翻一条，或者还得一条条点）" \
  "$R.dd('.rdc-row .td-translate').length > 1 && $R.dd('.rdc-row .td-translate').every((one) => one.dataset.translate === 'translated') \
   && $R.text(window.__rdText, 4).startsWith('译文：Saving this') && $R.d('.replies-translate')?.textContent === '全部显示原文'"

# —— 删评论：删楼主回的那条（它下面还有一条回复），回它的照后台挪到最外层，排在第一条那一整串后面
ab eval "$R.row(window.__rdText, 2).querySelector('.reply-delete').click(); true" >/dev/null
expect "删掉楼主那条：后台记下删了它，回它的那条挪到最外层、排在第一条后面、第二条前面，「还有 3 条」跟着它（防：回它的一起没了；挪到最底下）" \
  "window.__fakeShell.deletedComments.has('c' + window.__rdText + 'x2') && !$R.row(window.__rdText, 2) \
   && JSON.stringify($R.tops()) === JSON.stringify([1, 3, 4, 5].map((n) => 'c' + window.__rdText + 'x' + n)) \
   && !!$R.kids(window.__rdText, 3)?.querySelector('.rdc-more') && $R.d('.replies-n')?.textContent === '共 5 条'"

# —— 一张图：照推文那样排（不裁，点了看大图）；几张图：一次翻一张，右上角「1/3」，翻页点是 Reddit 的橙
ab eval "$R.card(window.__rdImage).click()" >/dev/null
expect "一张图的帖子：图在大标题和原帖之间，照推文那样一张（防：一张图也画成翻页的）" \
  "!!$R.d('.rdd-media .tw-media img') && !$R.d('.note-media') \
   && $R.d('.rdd-media').compareDocumentPosition($R.d('.rdd-body')) === Node.DOCUMENT_POSITION_FOLLOWING"
ab eval "(() => { const p = window.__fakeShell.picture; $R.swap(window.__rdMany, [900, 1600, 1200].map((h, k) => ({ kind: 'image', width: 1200, height: h,
  src: p(70 + k, 1200, h), state: 'done', file: (k + 1) + '.webp' })), {}); $R.card(window.__rdMany).click(); return true; })()" >/dev/null
expect "几张图的帖子：一次翻一张，右上角「1/3」，三个翻页点、亮的那个是 Reddit 的橙（防：几张图竖着排成一长串）" \
  "$R.d('.rdd-media .note-media')?.dataset.tone === 'reddit' && $R.dd('.rdd-media .note-dots > i').length === 3 \
   && $R.d('.rdd-media .note-count')?.textContent.replace(/\\s/g, '') === '1/3' \
   && getComputedStyle($R.d('.rdd-media .note-dots > i[data-on]')).backgroundColor === $R.paint('--c-reddit-orange')"
check "几张图那一块不比宽高：竖图整张放进去，不像小红书那样竖着占满（防：一张竖图把原帖顶到屏幕外）" \
  "(() => { const r = $R.d('.rdd-media .note-frame').getBoundingClientRect(); return r.height <= r.width + 0.5; })()"

# —— 视频帖：视频在原处放，下面有「文字稿」；链接帖：一行网址，点了交给浏览器
ab eval "(() => { const segments = [{ start: 0, end: 3, text: 'Hello from the video.' }, { start: 4, end: 7, text: 'Second line.' }];
  const transcript = { state: 'done', progress: 1, segments, models: { transcribed: '本机 · 测试' } };
  $R.swap(window.__rdMore, [{ kind: 'video', width: 1280, height: 720, src: window.__fakeShell.picture(80, 1280, 720), state: 'done',
    video: { file: 'DASHPlaylist.mpd', state: 'remote', lines: 720, qualities: [], src: null, transcript, number: null } }],
    { link: 'https://example.com/tools/notes' });
  $R.card(window.__rdMore).click(); return true; })()" >/dev/null
expect "视频帖：视频在大标题和原帖之间，himind 信息下面有「文字稿」（防：Reddit 的视频转了文字也看不到）" \
  "!!$R.d('.rdd-media .tw-media') && $R.dd('.rdd-trans .vt-seg').length === 2 && !!$R.d('.rdd-trans .vt-body')"
check "链接帖：原帖下面一行它指向的网址（防：链接帖只剩标题，不知道指向哪）" "$R.d('.rdd-link > [data-content]')?.textContent.includes('example.com')"
ab eval "$R.d('.rdd-link').click(); true" >/dev/null
check "点那一行网址：交给浏览器打开（防：在 himind 里跳走）" "$R.opened() === 'https://example.com/tools/notes'"

# —— 动图帖（第 08 张）：照推文的动图，在原处自己循环放、不出声，左下角写「GIF」；不当成几张图的轮播
# 能放的那段是 checks/pages/clip.webm（shellHelpers.js 的 sampleClip，和看大图检查的动图一样）
ab eval "window.__rdClip = false; window.__shell.sampleClip().then((src) => {
  $R.swap(window.__rdMany, [{ kind: 'clip', width: 640, height: 360, src, state: 'done', file: '1.mp4' }]);
  $R.card(window.__rdMany).click(); window.__rdClip = true; }); true" >/dev/null
ab wait --fn "window.__rdClip === true" >/dev/null
expect "动图帖：帖子里那一段照推文的动图画（循环、静音、左下角「GIF」），不是轮播（防：存下的动图在详情里不动、或当成一张图）" \
  "(() => { const v = $R.d('.rdd-media video.tw-clip'); return !!v && v.loop && v.muted && $R.d('.rdd-media .tw-media-badge')?.textContent === 'GIF'
    && !$R.d('.rdd-media .note-media'); })()"

# —— 转帖（第 07 张）：存成指向原帖的链接帖，那一行写「转自 r/版块」，点了在浏览器打开原帖
ab eval "(() => { $R.swap(window.__rdMore, [], { link: 'https://www.reddit.com/r/OtherBoard/comments/1orig01/the_original/', crosspost: 'r/OtherBoard' });
  $R.card(window.__rdMore).click(); return true; })()" >/dev/null
expect "转帖：原帖下面那一行写「转自 r/OtherBoard」（防：只写 reddit.com，看不出是转的哪个版块）" \
  "$R.d('.rdd-link > [data-content]')?.textContent === '转自 r/OtherBoard'"
ab eval "$R.d('.rdd-link').click(); true" >/dev/null
check "点「转自」那一行：在浏览器打开原帖" "$R.opened() === 'https://www.reddit.com/r/OtherBoard/comments/1orig01/the_original/'"
