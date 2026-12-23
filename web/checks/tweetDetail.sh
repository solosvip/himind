# 网页检查：推文详情（browserCheck.sh 拼进来跑，接在 shellPage.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 10 张工单）。
# 新原型的几条改写过来：详情宽度（X 那部分，分栏时；铺满在 shellPage.sh）、工具栏返回到标题（关闭按钮到作者隔 8）、
# 详情工具栏不写文件名（X 的：作者那一行滚上去以后工具栏才写作者）、分区小标题一种样式（评论区）、日期写法补齐的后半（「·」两边一样宽）。
# 还有：头像和列表第一条对齐、推文串的连线、配图不裁、作者补充展开别人的收起、评论区那一条停在工具栏下面、
# 引用、长文、视频封面、没下好没下成的图、链接和原帖交给浏览器打开（外框的 open）、后台没开时等它起来再要、待补全的那条。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
D="$S.\$('.detail-pane .tweet-detail')"
first="window.__fakeShell.items[0]"
opened="window.__fakeShell.sent.filter((m) => m.type === 'open').map((m) => m.url)"

ab eval "$S.rows()[0].click()" >/dev/null
expect "点第一条：详情要到了，推文串两条、评论都画出来" "$D?.dataset.phase === 'ready' && $S.\$\$('.detail-pane .thread-item').length === 2 && $S.\$\$('.detail-pane .reply').length > 0"
check "问后台要的是这一条的详情（防：要错一条，或者只照列表里那一行画）" "$S.detailRequests().includes('/v1/items/detail?id=' + $first.id)"
check "头像和左边列表第一条的头像在同一条横线上（离工具栏都是 20）" "Math.abs($S.box($S.\$('.td-head .avatar')).top - $S.box($S.rows()[0].querySelector('.item-row-avatar')).top) < 0.5"
check "详情宽度：分栏时详情比读的一组窄，正文占满详情、两边各留 28（防：正文顶到边上，或者按 640 排、右边被切掉）" "(() => { const b = $S.box($D), s = $S.box($S.\$('.detail-inner')); \
  return Math.abs(b.width - Math.min($S.px('--detail-read-w'), s.width - 2 * $S.px('--detail-gutter'))) < 0.5 \
  && Math.abs(b.left - s.left - $S.px('--detail-gutter')) < 0.5; })()"
check "正文和列表一样 15（点进去字不变大，DESIGN.md「字」）" "getComputedStyle($S.\$('.tweet-detail-text')).fontSize === getComputedStyle($S.rows()[0].querySelector('.item-row-lead')).fontSize"
check "正文里半粗的那句和列表里露的是同一句，别的字不粗（防：点进来找不到刚才看的那句，或者一大块都是粗的）" "(() => {
  const lead = $S.\$('.tweet-detail-text .prose-lead'), row = $S.rows()[0].querySelector('.item-row-lead');
  return lead.textContent === row.textContent && getComputedStyle(lead).fontWeight === getComputedStyle(row).fontWeight \
    && getComputedStyle($S.\$('.tweet-detail-text')).fontWeight === '400' && $S.\$\$('.thread-item .prose-lead, .reply .prose-lead').length === 0; })()"

# —— 工具栏：作者那一行看得见时不写作者（免得一上来写两遍），滚到工具栏底下了再淡入
tb="$S.\$('.detail-pane .tb')"
check "一打开：工具栏上的作者先藏着（防：工具栏和作者那一行一上来写两遍）" "$tb.dataset.title === 'later' && getComputedStyle($S.\$('.detail-pane .tb-title')).opacity === '0' && $S.\$('.detail-pane .tb-h-name').textContent === $first.author_name"
check "工具栏返回到标题：关闭按钮到作者隔 8，和列表的返回按钮到标题一样" "$S.box($S.\$('.detail-pane .tb-h > :first-child')).left - $S.box($S.\$('.detail-pane .tb > .capsule')).right === 8"
ab eval "$S.\$('.detail-pane .scroller').scrollTop = 160" >/dev/null
expect "往下滚到作者那一行钻进工具栏底下：工具栏淡入作者" "$tb.dataset.title === 'on' && getComputedStyle($S.\$('.detail-pane .tb-title')).opacity === '1'"
# 顶上那一条和推文列表的一样：几乎不透、下面一条细线，线一直接到竖线（界面整理第 03 张）
edge="$S.\$('.detail-body:not(.detail-ghost) > .edge')"
join="getComputedStyle($S.\$('.divider'), '::after').boxShadow.split('rgba').length - 1"
check "滚起来：工具栏那一条和列表的一样高、一样不透，下面一条细线，接到竖线上（防：右边淡出、左边一条线，两边不是一套）" "(() => {
  const list = $S.\$('.lane-pane > .edge');
  return $S.box($edge).bottom === $S.box(list).bottom && getComputedStyle($edge).maskImage === 'none' && getComputedStyle(list).boxShadow !== 'none' \
    && getComputedStyle($edge, '::after').boxShadow !== 'none' && getComputedStyle($edge, '::after').top === $S.box($edge).height + 'px' \
    && getComputedStyle($edge, '::before').opacity === getComputedStyle(list, '::before').opacity && $join === 2; })()"
ab eval "$S.\$('.detail-pane .scroller').scrollTop = 0" >/dev/null
expect "滚回顶上：工具栏上的作者又藏起来，那条细线也没了，只剩底下那条接着竖线" "$tb.dataset.title === 'later' && getComputedStyle($edge).opacity === '0' && $join === 1"

# —— 主推文：配图不裁，日期和互动数一行
check "配图一张张往下排、铺满这一栏，每张照原图的比例整张显示（防：详情里也裁成网格，看不全）" "(() => { const cells = $S.\$\$('.tweet-detail > .tw-media .tw-media-cell'), media = $first.media; return cells.length === media.length && cells.every((c, n) => { const b = $S.box(c); return Math.abs(b.width - $S.box($D).width) < 0.5 && Math.abs(b.width / b.height - media[n].width / media[n].height) < 0.01; }); })()"
check "每张各自圆角（r-block）、各画一圈细边，上下两张隔 sp-8（待定第 28 张；防：几张连成一整块，以为是一张）" "(() => { const cells = $S.\$\$('.tweet-detail > .tw-media .tw-media-cell'); if (cells.length < 2) return false; const r = $S.px('--r-block'), gap = $S.px('--sp-8'); return cells.every((c) => parseFloat(getComputedStyle(c).borderTopLeftRadius) === r && parseFloat(getComputedStyle(c).borderBottomRightRadius) === r && getComputedStyle(c).overflow === 'hidden' && getComputedStyle(c, '::after').boxShadow !== 'none') && cells.slice(1).every((c, n) => Math.abs($S.box(c).top - $S.box(cells[n]).bottom - gap) < 0.5) && getComputedStyle(cells[0].parentElement, '::after').content === 'none'; })()"
check "日期和查看、转帖、喜欢、回复写成一行：41万 查看、上千加逗号" "(() => { const t = $S.\$('.td-time').textContent; return /^(\\d{4}年)?\\d{1,2}月\\d{1,2}日·41万查看·860转帖·5,400喜欢·128回复$/.test(t); })()"
check "悬停在日期上看得到几点几分" "/^\\d{4}年\\d{1,2}月\\d{1,2}日 \\d{2}:\\d{2}$/.test($S.\$('.td-time time').title)"
check "日期写法补齐：「·」是单独一个元素，两边一样宽" "(() => { const dots = $S.\$\$('.detail-pane .td-time .counts-dot'); return dots.length === 4 && dots.every((d) => {
  const r = $S.box(d), a = $S.box(d.previousElementSibling), b = $S.box(d.nextElementSibling);
  return Math.abs((r.left - a.right) - (b.left - r.right)) <= 0.5; }); })()"

# —— 推文串：一条连续的线
check "推文串每条写「推文串 2/3」「推文串 3/3」" "JSON.stringify($S.\$\$('.thread-item .tw-meta').map((m) => m.textContent.split(' · ')[1])) === JSON.stringify(['推文串 2/3', '推文串 3/3'])"
check "推文串的头像和主推文对齐在同一条内容线上" "$S.box($S.\$('.thread-item .avatar')).left === $S.box($S.\$('.td-head .avatar')).left"
check "推文串的连线：从这一条头像下面 4 连到下一条头像上面 4，压在头像中线上；最后一条下面不画（防：线断开、戳进头像，或者拖出一截）" "(() => { const [a, b] = $S.\$\$('.thread-item'), s = getComputedStyle(a, '::after'), ra = $S.box(a), av = $S.box(a.querySelector('.avatar')), next = $S.box(b.querySelector('.avatar')); const top = ra.top + parseFloat(s.top), bottom = ra.bottom - parseFloat(s.bottom), mid = ra.left + parseFloat(s.left) + parseFloat(s.width) / 2; return Math.abs(top - av.bottom - 4) < 0.5 && Math.abs(next.top - bottom - 4) < 0.5 && Math.abs(mid - (av.left + av.width / 2)) < 0.5 && getComputedStyle(b, '::after').content === 'none'; })()"

# —— 评论区
check "分区小标题一种样式：「评论区」15 半粗、正文颜色" "(() => { const s = getComputedStyle($S.\$('.replies-t')); return s.fontSize === '15px' && s.fontWeight === '600' && s.color === getComputedStyle($S.\$('.tweet-detail-text')).color; })()"
check "作者补充默认展开、标「作者补充」；别人的收在「其他人的评论 · 4 条」里（防：别人的评论把作者补的那几句淹没）" "(() => { const shown = $S.\$\$('.replies > .reply-group .reply'); return shown.length === 2 && shown.every((r) => r.querySelector('.self-badge')?.textContent === '作者补充') && $S.\$('.replies-toggle').textContent === '其他人的评论 · 4 条' && $S.\$('.replies-toggle').getAttribute('aria-expanded') === 'false' && $S.box($S.\$('.replies-others')).height === 0 && $S.\$('.replies-others').inert; })()"
check "收起的那几条读屏念不到、键盘也走不到（防：看不见的评论被读屏念出来）" "$S.\$('.replies-others').inert === true"
check "评论区顶上写一共收到几条" "$S.\$('.replies-n').textContent === '共 6 条'"
ab eval "$S.\$('.replies-toggle').click()" >/dev/null
expect "点「其他人的评论」：用布局的弹簧展开，按钮改写「收起其他人的评论」" "$S.box($S.\$('.replies-others')).height > 0 && !$S.animating() && $S.\$('.replies-toggle').getAttribute('aria-expanded') === 'true' && $S.\$('.replies-toggle').textContent === '收起其他人的评论' && !$S.\$('.replies-others').inert && $S.\$\$('.replies-others .reply').length === 4"
check "别人的评论不标「作者补充」" "!$S.\$('.replies-others .self-badge')"
ab set viewport 1440 600 >/dev/null
ab eval "(() => { const sc = $S.\$('.detail-pane .scroller'); sc.scrollTop = sc.scrollHeight; return true; })()" >/dev/null
expect "往下滚：评论区那一条停在工具栏下面，垫着纸、盖住底下滚过去的评论（防：钻到工具栏后面，或者透出底下的字）" "(() => { const bar = $S.box($S.\$('.replies-bar')); return Math.abs(bar.top - $S.box($tb).bottom) < 0.5 && getComputedStyle($S.\$('.replies-bar')).backgroundImage !== 'none'; })()"
expect "它停在那儿时和工具栏算一条：细线挪到它下沿，接竖线的那截跟着挪（防：两条线夹着一行字，或者从很上面一下跳到底时认不出停住了）" "(() => {
  const end = $S.box($S.\$('.replies-bar')).bottom, tops = [getComputedStyle($edge, '::after').top, getComputedStyle($S.\$('.divider'), '::after').top];
  return tops.every((one) => one === end + 'px') && $join === 2; })()"
check "右边的笔画都贴着正文的右边：标题上的「⋯」、每条评论的垃圾桶、最底下那几颗（防：按钮比图标大一圈，图标看着缩进去一截）" "(() => {
  const end = $S.box($S.\$('.tweet-detail-text')).right, ink = (s) => Math.max(...$S.\$\$(s).map((one) => one.getBoundingClientRect().right));
  return ['.replies-more path', '.reply-delete path', '.detail-pane .info-bar-acts path'].every((s) => Math.abs(ink(s) - end) < 0.5); })()"
check "评论之间的细线左右都和正文对齐，横着滚不动（防：线头伸出去一截、悬在半空，又接不到竖线）" "(() => {
  const main = $S.box($S.\$('.tweet-detail-text')), sc = $S.\$('.detail-pane .scroller');
  return $S.\$\$('.replies-others .reply-group').every((one) => {
    const b = $S.box(one);
    return b.left === main.left && b.right === main.right && getComputedStyle(one).boxShadow !== 'none';
  }) \
    && sc.scrollWidth === sc.clientWidth; })()"
ab set viewport 1440 900 >/dev/null
ab eval "$S.\$('.replies-toggle').click()" >/dev/null
expect "再点一下：收起来" "$S.box($S.\$('.replies-others')).height === 0 && $S.\$('.replies-toggle').getAttribute('aria-expanded') === 'false'"

# —— 编一份带引用、视频、动图、没下好没下成的图、长文、链接的，换上
ab eval "(() => { const f = window.__fakeShell, it = $first, pic = (n, w, h) => f.picture(n, w, h);
  const post = (extra) => ({ id: 'p', url: it.url, author_handle: it.author_handle, author_name: it.author_name, text: '', published_at: it.published_at, media: [], quote: [], ...extra });
  window.__custom = { link: 'https://github.com/some/very/long/repository/name', video: 'https://x.com/amu_tools/status/1/video/1', quote: 'https://x.com/carol/status/50', quoteLink: 'https://example.com/a' };
  f.setDetail(it.id, { id: it.id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@' + it.author_handle + '/内容.md',
    root: post({ id: '1', text: '看这个 ' + window.__custom.link, stats: it.stats, media: [
      { kind: 'video', width: 1280, height: 720, src: pic(3, 1280, 720), state: 'done', link: window.__custom.video },
      { kind: 'clip', width: 640, height: 480, src: pic(4, 640, 480), state: 'done' },
      { kind: 'image', width: 1200, height: 900, state: 'failed', error: '无法连接网络' },
      { kind: 'image', width: 900, height: 1200, state: 'pending' } ],
      quote: [post({ id: 'q', url: window.__custom.quote, author_handle: 'carol', author_name: 'Carol', text: '被引用的那条 ' + window.__custom.quoteLink, media: [{ kind: 'image', width: 1200, height: 800, src: pic(5, 1200, 800), state: 'done' }] })] }),
    thread: [post({ id: '2', text: 'https://x.com/i/article/1', article: { title: '长文标题', blocks: [
      { kind: 'paragraph', text: '一段话' }, { kind: 'heading', text: '小标题', level: 1 }, { kind: 'bullet', text: '第一点' }, { kind: 'bullet', text: '第二点' },
      { kind: 'numbered', text: '第一步' }, { kind: 'quote', text: '引用的话' }, { kind: 'code', text: 'npm run check' }, { kind: 'markdown', text: '\`\`\`plaintext\nhimind/\n├── app/\n└── web/   # 见 demo.vercel.app\n\`\`\`' }, { kind: 'markdown', text: '| 项 | 值 |\n| --- | --- |\n| 甲 | 1 |' }, { kind: 'divider' }, { kind: 'tweet', url: 'https://x.com/someone/status/9' },
      { kind: 'media', medium: { kind: 'image', width: 1200, height: 800, src: pic(7, 1200, 800), state: 'done' } }, { kind: 'media', medium: { kind: 'image', width: 800, height: 1200, src: pic(8, 800, 1200), state: 'done' } } ],
      cover: { kind: 'image', width: 1600, height: 900, src: pic(6, 1600, 900), state: 'done' } } })],
    comments: [] }); return true; })()" >/dev/null
expect "后台说这一条变了：详情再要一次，换上新的那份" "$S.\$('.tweet-detail-text')?.textContent.startsWith('看这个 ')"
check "正文里的链接是 X 的蓝色，显示时去掉 https://、太长的截一截，悬停看全的" "(() => { const a = $S.\$('.tweet-detail-text a.tw-link'); return a && a.textContent === 'github.com/some/very/long/rep…' && a.title === window.__custom.link && getComputedStyle(a).color === $S.color('--c-x-blue'); })()"
ab eval "$S.\$('.tweet-detail-text a.tw-link').click()" >/dev/null
check "点正文里的链接：交给外框用浏览器打开，窗口里的页面不跳走（防：窗口里打开了 X 的网页）" "$opened.at(-1) === window.__custom.link && location.pathname.endsWith('/web/index.html')"
check "视频是封面加正中一个播放标记（防：视频那一格空着，看不出是视频）" "(() => { const v = $S.\$('.tweet-detail > .tw-media .tw-video'), p = v?.querySelector('.tw-play'); if (!p) return false; const a = $S.box(v), b = $S.box(p); return !!v.querySelector('.picture img') && Math.abs((a.left + a.right) - (b.left + b.right)) <= 1 && Math.abs(a.mid - b.mid) <= 1 && b.width === $S.px('--h-play'); })()"
ab eval "$S.\$('.tweet-detail > .tw-media .tw-video').click()" >/dev/null
check "点视频：用浏览器打开 X 上的这段视频（在线播放和下载是第 2 段）" "$opened.at(-1) === window.__custom.video"
check "动图原地循环放、没声音，左下角写 GIF" "(() => { const c = $S.\$\$('.tweet-detail > .tw-media .tw-media-cell')[1], v = c.querySelector('video'); return v && v.muted && v.loop && c.querySelector('.tw-media-badge')?.textContent === 'GIF'; })()"
check "没下成的图：灰底上写一句原因（防：一块灰不知道怎么回事）" "$S.\$\$('.tweet-detail > .tw-media .tw-media-cell')[2].querySelector('.tw-media-note')?.textContent === '图片下载失败：无法连接网络'"
check "没下好的图：按原图的比例占好位置、浅灰，不画坏图（防：图下好以后下面的字往下跳）" "(() => { const c = $S.\$\$('.tweet-detail > .tw-media .tw-media-cell')[3], b = $S.box(c); return !c.querySelector('img') && c.querySelector('.picture').dataset.phase === 'empty' && Math.abs(b.width / b.height - 900 / 1200) < 0.01; })()"
check "引用的那条：细边圆角的卡片，写着它的作者、正文和配图" "(() => { const q = $S.\$('.td-quote'); return q && q.querySelector('.td-quote-name').textContent === 'Carol' && q.querySelector('.td-quote-text').textContent.startsWith('被引用的那条') && !!q.querySelector('.tw-media .picture') && getComputedStyle(q).boxShadow !== 'none' && getComputedStyle(q).borderRadius === $S.px('--r-block') + 'px'; })()"
ab eval "$S.\$('.td-quote a.tw-link').click()" >/dev/null
check "点引用里的链接：打开那个链接，不是打开引用的那条" "$opened.at(-1) === window.__custom.quoteLink && $opened.filter((u) => u === window.__custom.quote).length === 0"
ab eval "$S.\$('.td-quote-text').click()" >/dev/null
check "点引用卡片别的地方：用浏览器打开被引用的那条" "$opened.at(-1) === window.__custom.quote"
check "长文：标题、一段段、小标题、连着的列表项并成一个列表、引用、代码、分隔线、引用的推文；推文自己那个链接不再写" "(() => { const a = $S.\$('.thread-item .td-article'); return a && a.querySelector('.td-article-title').textContent === '长文标题' && a.querySelector('.td-article-h').textContent === '小标题' && a.querySelector('ul').children.length === 2 && a.querySelector('ol').children.length === 1 && !!a.querySelector('blockquote') && a.querySelector('pre').textContent === 'npm run check' && !!a.querySelector('hr') && a.querySelector('.td-article-tweet').textContent.endsWith('x.com/someone/status/9') && !$S.\$('.thread-item .tw-text'); })()"
# —— 长文里作者贴的代码（X 的 MARKDOWN 块，待定第 27 张）：照 MD 文件的排法画
check "长文里作者贴的代码块：画成代码框，左上角写语言，看不到反引号，树形目录照原样、里面的网址不染蓝；贴的表格排成表格（防：\`\`\`plaintext 原样露出来、竖线对不齐、网址染成链接）" "(() => { const a = $S.\$('.thread-item .td-article'), c = a?.querySelector('.td-article-md .md-code'); return !!c && c.querySelector('.md-code-lang')?.textContent === 'plaintext' && c.querySelector('pre').textContent === 'himind/\n├── app/\n└── web/   # 见 demo.vercel.app' && getComputedStyle(c.querySelector('pre')).whiteSpace === 'pre-wrap' && !c.querySelector('a') && !a.textContent.includes('\`\`\`') && a.querySelectorAll('.td-article-md table td').length === 2; })()"
ab eval "$S.\$('.thread-item .td-article-md .md-code-copy').click()" >/dev/null
expect "点代码框右上角「复制」：拷的是框里的字（防：拷进去带着反引号、语言名）" "window.__fakeShell.sent.filter((one) => one.type === 'copy').at(-1)?.text === 'himind/\n├── app/\n└── web/   # 见 demo.vercel.app'"
# —— 长文里的封面和插图点了看大图，一篇里的图算一组、前后翻（待定第 42 张）
check "长文的封面和两张插图都能点开看大图（防：长文里的图点了没反应）" "$S.\$\$('.thread-item .td-article .tw-media-zoom').length === 3"
ab eval "$S.\$\$('.thread-item .td-article .tw-media-zoom')[1].click()" >/dev/null
expect "点第一张插图：看大图从它开始，写「2 / 3」（封面算第 1 张）" "!!$S.\$('.qv:not([data-leaving])') && $S.\$('.qv .qv-count')?.textContent === '2 / 3' && $S.\$('.qv .qv-img')?.getAttribute('src') === window.__fakeShell.picture(7, 1200, 800)"
ab press ArrowRight >/dev/null
expect "按 → 翻到第二张插图「3 / 3」" "$S.\$('.qv .qv-count')?.textContent === '3 / 3' && $S.\$('.qv .qv-img')?.getAttribute('src') === window.__fakeShell.picture(8, 800, 1200)"
ab press Escape >/dev/null
expect "按 Esc 关掉看大图" "!$S.\$('.qv')"
check "没有评论：写「没有评论」" "$S.\$('.replies-empty')?.textContent === '没有评论' && !$S.\$('.replies-toggle')"

# —— 在浏览器打开原帖：工具栏右边的按钮、按 O
check "工具栏右边一颗胶囊只有三个：标星、在浏览器打开原帖、更多（分类、为什么收、复制路径都在最底下那一条）；「在浏览器打开原帖」悬停写快捷键 O" \
  "(() => { const bs = $S.\$\$('.detail-pane .tb-right .cap-button'), b = bs.find((one) => one.getAttribute('aria-label') === '在浏览器打开原帖'); \
  return JSON.stringify(bs.map((one) => one.getAttribute('aria-label'))) === JSON.stringify([$first.starred ? '取消标星' : '标星', '在浏览器打开原帖', '更多']) \
  && b.dataset.tipKey === 'O'; })()"
ab eval "$S.\$('.detail-pane .tb-right [aria-label=\"在浏览器打开原帖\"]').click()" >/dev/null
check "点它：用浏览器打开这一条的原帖" "$opened.at(-1) === $first.url"
ab eval "window.__opens = $opened.length; $S.hit('KeyO', 'o')" >/dev/null
check "按 O：也是打开原帖" "$opened.length === window.__opens + 1 && $opened.at(-1) === $first.url"

# —— 后台没开：照列表那一行先画，起来了自己再要
ab eval "window.__fakeShell.setOnline(false); $S.rows()[1].click()" >/dev/null
expect "后台没开时打开一条：照列表里那一行先画作者和正文，不画空白（防：一片空白）" "$D?.dataset.phase === 'offline' && $S.\$('.tweet-detail-author').textContent === '@' + window.__fakeShell.items[1].author_handle && $S.\$('.tweet-detail-text').textContent.length > 0 && !$S.\$('.replies')"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台起来了：自己再要，推文串和评论接着画出来" "$D?.dataset.phase === 'ready' && !!$S.\$('.replies')"

# —— 待补全的那条：不问后台要详情，写一句说明和「在浏览器打开原帖」
ab eval "window.__pendingId = window.__fakeShell.add({ authorHandle: 'amu_tools', lead: 'https://x.com/amu_tools/status/1855', wire: { needs_completion: true, url: 'https://x.com/amu_tools/status/1855' } })" >/dev/null
expect "收进一条只存了链接的" "$S.rows()[0]?.dataset.itemId === String(window.__pendingId)"
ab eval "$S.rows()[0].click()" >/dev/null
expect "打开它：全文的位置写一句说明，下面「在浏览器打开原帖」" "!!$S.\$('.tweet-detail-pending') && $S.\$('.tweet-detail .td-actions .button')?.textContent === '在浏览器打开原帖'"
check "待补全的不问后台要详情（后台也没有）" "!$S.detailRequests().includes('/v1/items/detail?id=' + window.__pendingId)"
ab eval "$S.\$('.tweet-detail .td-actions .button').click()" >/dev/null
check "点「在浏览器打开原帖」：打开存着的那个链接" "$opened.at(-1) === 'https://x.com/amu_tools/status/1855'"
no_page_errors "推文详情"
