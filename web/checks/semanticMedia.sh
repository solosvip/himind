# 网页检查：按意思搜图片、视频（搜索第 07 张；browserCheck.sh 拼进来跑，接在 semanticSearch.sh 后面，用 searchPanel.sh 的 $P、semanticSearch.sh 的 $Q 和 $L、browserCheck.sh 里的 $S）。
# 看：搜到的那一页工具栏上「搜什么」点开，「图片」「视频」后面写这个范围里能搜的几条（勾上含评论重数），是 0 的灰着、菜单底下说为什么，点了去设置那一页（没下载去「收集」，还在算去「AI 功能」，
# 图片视频各说各的），数不出来时不灰着；搜图片：列表那一行里命中的那一格框起来；命中的在评论、引用里：行下面一小张框着的图加一句；搜视频：那一格框起来、右下角写第几秒；
# 点开：详情里那一张框起来、滚到看得见（评论里的先把「其他人的评论」展开，引用里的框在引用卡片里），视频从那一秒放。假后台在 fakeSemantic.ts（mediaCounts、mediaHits 在 fakeLocal.ts）。每个 ✓ 后面写着它防什么问题。
ab eval "$(cat <<'JS'
window.__sm = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const pic = (w, h, color) => 'data:image/svg+xml;utf8,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="' + w + '" height="' + h + '"><rect width="100%" height="100%" fill="' + color + '"/></svg>');
  // 网页叫视频跳到第几秒：记下来（那段只有 3 秒，跳过去会停在末尾，看 currentTime 看不出要的是第几秒）
  const seeks = [];
  const time = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'currentTime');
  Object.defineProperty(HTMLMediaElement.prototype, 'currentTime', { configurable: true, get() { return time.get.call(this); }, set(value) { seeks.push(value); time.set.call(this, value); } });
  const unspy = () => Object.defineProperty(HTMLMediaElement.prototype, 'currentTime', time);
  const items = window.__ss.items;
  const radio = (name) => items().find((one) => one.getAttribute('role') === 'menuitemradio' && one.textContent.startsWith(name));
  const said = (one, part) => one.querySelector('.menu-' + part)?.textContent;
  const hints = () => items().filter((one) => said(one, 'detail')).map((one) => said(one, 'detail') + '｜' + said(one, 'name'));
  const go = (label) => items().find((one) => one.querySelector('.menu-name').textContent === label)?.click();
  // 点开「搜什么」。菜单是点的那一刻写好的：数还没回来（灰着、没写数）就收起来等一等再点
  const wait = (ms) => new Promise((done) => setTimeout(done, ms));
  const menu = async () => {
    for (let n = 0; n < 60; n++) {
      window.__ss.tool()?.click();
      await wait(60);
      const picture = radio('图片');
      if (picture && !(picture.disabled && !picture.querySelector('.menu-value'))) return true;
      if (picture) S.hit('Escape');
      await wait(200);
    }
    return false;
  };
  const counted = () => F().sent.filter((m) => m.type === 'request' && m.path.startsWith('/v1/items/semantic/media?')).map((m) => decodeURIComponent(m.path));
  const rowOf = (id) => S.$('.item-row[data-item-id="' + id + '"]');
  const openRow = (id) => rowOf(id)?.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }));
  const cells = (row) => [...(row?.querySelectorAll('.tw-media-cell') ?? [])];
  const framed = (row) => cells(row).flatMap((cell, n) => (cell.hasAttribute('data-hit') ? [n] : []));
  // 框真的画出来了（不只是标了 data-hit）
  const ring = (el) => !!el && getComputedStyle(el, '::after').boxShadow !== 'none';
  const detail = () => S.$('.detail-pane .detail-body:not(.detail-ghost) .tweet-detail[data-phase=ready]');
  const scroller = () => detail()?.closest('.scroller') ?? null;
  const seen = (el) => !!el && S.inside(S.box(el), S.box(scroller()));
  return { pic, seeks, unspy, radio, hints, go, menu, counted, rowOf, openRow, cells, framed, ring, detail, scroller, seen };
})();
// 要一小段能放的视频（shellHelpers.js 的 sampleClip；searchPanel.sh 重开过页面，videoDownload.sh 要的不在了）
window.__shell.sampleClip().then((src) => { window.__sm.webm = src; });
true
JS
)" >/dev/null
M=window.__sm
expect "拿到了一小段能放的视频（检查自己的准备）" "typeof $M.webm === 'string'"

# —— 四条：两张图的、一个视频的、图在评论里的（行里没图）、图在引用里的；搜图片时后两条命中评论、引用里那张
ab eval "(() => { const f = window.__fakeShell, p = $M.pic;
  $M.a = f.add({ authorHandle: 'sea_view', lead: '海边的日落 两张', wire: { media: [{ kind: 'image', width: 1200, height: 800, thumb: p(1200, 800, '#a65b7f') }, { kind: 'image', width: 1200, height: 800, thumb: p(1200, 800, '#5b7fa6') }] } });
  $M.b = f.add({ authorHandle: 'sea_view', lead: '海边的日落 视频', wire: { media: [{ kind: 'video', width: 1280, height: 720, thumb: p(1280, 720, '#5b7fa6') }] } });
  $M.c = f.add({ authorHandle: 'sea_view', lead: '海边的日落 评论里有图' });
  $M.d = f.add({ authorHandle: 'sea_view', lead: '海边的日落 引用' });
  f.local.mediaHits = { [$M.c]: { kind: 'image', name: '9.webp', comment: true, thumb: p(400, 300, '#7fa65b') }, [$M.d]: { kind: 'image', name: '4.webp', comment: false, thumb: p(400, 300, '#a6a65b') } };
  const base = (id, over) => { const it = f.items.find((one) => one.id === id);
    return { id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@sea_view/内容.md', thread: [], comments: [],
      ...over, root: { id: String(id), url: it.url, author_handle: 'sea_view', author_name: 'sea_view', text: it.lead, media: [], ...over.root } }; };
  const image = (file, color) => ({ kind: 'image', width: 1200, height: 800, src: p(1200, 800, color), state: 'done', file });
  f.setDetail($M.a, base($M.a, { root: { media: [image('1.webp', '#a65b7f'), image('2.webp', '#5b7fa6')] } }));
  f.setDetail($M.b, base($M.b, { root: { media: [{ kind: 'video', width: 1280, height: 720, src: p(1280, 720, '#5b7fa6'), state: 'done', file: '1.mp4',
    video: { file: '1.mp4', state: 'done', src: $M.webm, lines: 720, qualities: [] } }] } }));
  // 正文很长：评论里那张在第一屏下面，要滚过去才看得见；头一行里正好也有搜的那个词
  f.setDetail($M.c, base($M.c, { root: { text: Array.from({ length: 60 }, (_, n) => (n ? '海边的日落，第 ' : '海边日落，第 ') + (n + 1) + ' 行').join('\n') },
    comments: [{ by_author: false, replies: [], post: { id: 'c1', url: 'https://x.com/someone/status/91', author_handle: 'someone', author_name: '路人', text: '我也拍到了', media: [image('9.webp', '#7fa65b')] } }] }));
  f.setDetail($M.d, base($M.d, { root: { quote: [{ id: 'q1', url: 'https://x.com/other/status/92', author_handle: 'other', author_name: '别人', text: '原来那条',
    media: [image('3.webp', '#5ba67f'), image('4.webp', '#a6a65b')] }] } }));
  return true; })()" >/dev/null

# —— 「搜什么」：图片、视频后面的数
q='海边日落'
# 换一份数，重新搜到那一页，点开「搜什么」
search_again() {
  ab eval "$L.mediaCounts = $1; $S.\$('[data-source=x]').click()" >/dev/null
  expect "（在全部推文）" "$S.title() === '全部推文' && !!$P.mag()"
  ab eval "$P.mag().click()" >/dev/null
  expect "（打开底下的框）" "!!$P.panel()"
  ab eval "$P.type('$q'); $P.key('Enter')" >/dev/null
  expect "（搜到的那一页，工具栏上有「搜什么」）" "$S.title() === '搜索「$q」' && !!$Q.tool()"
  ab eval "$M.menu()" >/dev/null
}
ab eval "Object.assign($L.models.semantic, { state: 'ready', on: true, running: true, progress: 100 }); window.__fakeShell.setActive(true)" >/dev/null
search_again '{ images: 37, videos: 5, waiting: 0 }'
expect "图片、视频后面写能搜的几条，都能选（防：不知道这个范围里有多少图能搜，搜空了才知道）" "$Q.same($Q.whats(), ['文字*', '图片 37', '视频 5', '全部'])"
check "数的是这个来源、不看打的字，不含评论（防：数的和要搜的不是一个范围）" "(() => { const one = $M.counted().at(-1) ?? ''; return one.includes('source=x') && !one.includes('q=') && !one.includes('comments='); })()"
check "都能搜时底下不说话（防：每次点开都顶着一句提示）" "$M.hints().length === 0"
ab eval "$Q.comments().click()" >/dev/null
expect "勾上含评论：重数一遍，这回带着评论（防：评论里的图不算进去，数和搜到的对不上）" "$M.counted().at(-1)?.includes('comments=1')"

# —— 一张都没下：灰着，说没下载，点了去设置「收集」
search_again '{ images: 0, videos: 0 }'
expect "一张都没下：图片、视频写 0、灰着（防：点了搜出一片空白）" "$Q.same($Q.whats(), ['文字*', '图片 0-', '视频 0-', '全部'])"
expect "底下说为什么、点了去哪（防：灰着不知道怎么才能搜）" "$Q.same($M.hints(), ['未下载图片、视频，无法搜索其中的内容｜打开设置'])"
ab eval "$M.go('打开设置')" >/dev/null
expect "点「打开设置」：到设置「收集」那一页（下不下媒体在那里开）（防：点了没反应，或去错一页）" "!!document.querySelector('.settings[data-tab=\"收集\"]')"
ab eval "document.querySelector('.sb [data-leave]').click()" >/dev/null
expect "（回到列表）" "!document.querySelector('.settings') && !!$P.mag()"

# —— 图片下好了还没算完、视频没下：两行各说各的，还在算的去「AI 功能」看
search_again '{ images: 0, videos: 0, waitingImages: 1200 }'
expect "图片下好了还没算完：说「图片正在建立索引」，不叫人去开下载；视频没下照样说没下载（防：刚装上新版就叫人再开一遍下载，或说视频在算其实一个没下）" "$Q.same($M.hints(), ['图片正在建立索引，完成后即可搜索｜查看', '未下载视频，无法搜索视频画面｜打开设置'])"
ab eval "$M.go('查看')" >/dev/null
expect "点「查看」：到设置「AI 功能」那一页（防：不知道算到哪了）" "!!document.querySelector('.settings[data-tab=\"AI 功能\"]')"
ab eval "document.querySelector('.sb [data-leave]').click()" >/dev/null
expect "（回到列表）" "!document.querySelector('.settings') && !!$P.mag()"

# —— 数不出来：不灰着、不写数、不说话（搜的时候后台自己说为什么）
search_again "'failed'"
expect "数不出来：图片、视频照样能选，不写数，下面不说话（防：后台一时没回，图片视频就灰着、也不说为什么）" "$Q.same($Q.whats(), ['文字*', '图片', '视频', '全部']) && $M.hints().length === 0"

# —— 搜图片
search_again null
expect "（照收藏数：有图、有视频的都不是 0）" "!$M.radio('图片')?.disabled && !$M.radio('视频')?.disabled"
ab eval "$M.radio('图片').click(); true" >/dev/null
expect "选「图片」：当场重搜，问的时候带 what=image，那一颗写着「图片」（防：选了图片照旧搜文字）" "$Q.tool().textContent === '图片' && $Q.semantic().at(-1)?.includes('what=image') && !!$M.rowOf($M.a)"
check "只出图里对得上的：只有视频的那条不出（防：搜图片出来一串没图的）" "!$M.rowOf($M.b) && !!$M.rowOf($M.c)"
check "两张图的那一行：框起来的是命中的第二张，框画出来了（防：看不出是哪张图对上的）" "$Q.same($M.framed($M.rowOf($M.a)), [1]) && $M.ring($M.cells($M.rowOf($M.a))[1])"
check "命中的是图，那一格不写秒数" "!$M.rowOf($M.a).querySelector('.tw-media-time')"
check "命中的在评论里：行下面一小张框着的图，写「匹配到评论中的图片」（防：行里没图，看不出为什么搜到它）" "(() => { const note = $M.rowOf($M.c).querySelector('.tw-hit-note'); return note?.textContent === '匹配到评论中的图片' && $M.ring(note.querySelector('.tw-hit-thumb[data-hit]')); })()"
check "命中的在引用里：写「匹配到此收藏中的图片」；命中的在行里的不多这一行（防：每行都顶着一句）" "$M.rowOf($M.d).querySelector('.tw-hit-note')?.textContent === '匹配到此收藏中的图片' && !$M.rowOf($M.a).querySelector('.tw-hit-note')"

# —— 点开：滚到命中的那张
ab eval "$M.openRow($M.a); true" >/dev/null
expect "点开两张图的那条：详情里第二张框起来（防：点开还要自己找是哪张）" "(() => { const d = $M.detail(); return !!d && $Q.same($M.cells(d.querySelector('.tw-media-stack')).flatMap((c, n) => (c.hasAttribute('data-hit') ? [n] : [])), [1]) && $M.ring(d.querySelectorAll('.tw-media-stack > .tw-media-cell')[1]); })()"
ab eval "$M.openRow($M.c); true" >/dev/null
expect "点开评论里有图的那条：「其他人的评论」自己展开（防：命中的图收在折起来的评论里，看不见）" "$M.detail()?.querySelector('.replies-toggle')?.getAttribute('aria-expanded') === 'true'"
expect "评论里那张框起来、滚到看得见（正文很长，它本来在第一屏下面）（防：点开了还要往下翻着找）" "(() => { const cell = $M.detail()?.querySelector('.reply .tw-media-cell[data-hit]'); return $M.ring(cell) && $M.scroller().scrollTop > 0 && $M.seen(cell); })()"
# 过十几帧再看：标黄那边要等排版停稳几帧才滚
later() { ab eval "(async () => { $1; for (let i = 0; i < 16; i++) await new Promise(requestAnimationFrame); return true; })()" >/dev/null }
later ""
check "正文头一行也有搜的词：标黄，还停在命中的那张（防：搜的是图，一点开却停在字那里）" \
  "CSS.highlights.get('search-hit')?.size > 0 && $M.scroller().scrollTop > 0 && $M.seen($M.detail().querySelector('.reply .tw-media-cell[data-hit]'))"
later "$M.scroller().scrollTop = 0"
check "只滚一回：自己滚回顶上，不再被拉回去（防：想看正文，一动就被拽回那张图）" "$M.scroller().scrollTop === 0"
ab eval "$M.openRow($M.d); true" >/dev/null
expect "点开引用里有图的那条：引用卡片里命中的第二张框起来（防：引用里的图点开找不到是哪张）" "(() => { const quote = $M.detail()?.querySelector('.td-quote'); return !!quote && $Q.same($M.framed(quote), [1]) && $M.ring($M.cells(quote)[1]); })()"

# —— 搜视频：写第几秒，打开从那一秒放
ab eval "$M.menu()" >/dev/null
expect "（点开「搜什么」，视频能选）" "$M.radio('视频')?.disabled === false"
# 换了一串，原来开着的那条不在里面，自己打开第一条（就是这个视频）：从搜之前就记着跳到哪
ab eval "$M.seeks.length = 0; $M.radio('视频').click(); true" >/dev/null
expect "搜视频：问的时候带 what=video，只有视频的那条出来" "$Q.semantic().at(-1)?.includes('what=video') && !!$M.rowOf($M.b) && !$M.rowOf($M.a)"
check "视频那一格框起来，右下角写命中的那一秒 1:04（防：一个长视频，不知道该看哪儿）" "$Q.same($M.framed($M.rowOf($M.b)), [0]) && $M.rowOf($M.b).querySelector('.tw-media-cell[data-hit] .tw-media-time')?.textContent === '1:04'"
ab eval "$M.openRow($M.b); true" >/dev/null
expect "打开这条：详情里的视频框起来，从第 64 秒放（防：打开从头放，还得自己拖到那里）" "(() => { const cell = $M.detail()?.querySelector('.tw-media-stack > .tw-media-cell[data-hit]'); return !!cell?.querySelector('video') && $M.seeks.includes(64); })()"

# —— 语义搜索换成接口的向量模型（待定第 303 张）：只认字，菜单里没有图片、视频、全部
ab eval "window.__smCounted = $M.counted().length; Object.assign(window.__fakeShell.ai, { agreedVectors: ['api.siliconflow.cn'] });
  window.__fakeShell.ai.models.push({ id: 'm9', name: '向量甲', url: 'https://api.siliconflow.cn/v1', model: 'bge-m3', embedding: true });
  window.__fakeShell.ai.uses.semanticSearch = 'm9'; window.__fakeShell.setActive(true)" >/dev/null
expect "换成接口的：正搜着视频，退回搜文字（防：停在搜视频，永远是空的）" "$Q.tool()?.textContent === '文字'"
ab eval "$Q.tool().click()" >/dev/null
expect "「搜什么」里只剩含评论，底下说用本地模型才搜得到画面、点了去哪换（防：点了图片，搜出一片空白）" \
  "$Q.whats().length === 0 && $Q.comments()?.getAttribute('aria-checked') === 'false' && $Q.same($M.hints(), ['使用本地模型时，可搜索图片和视频画面｜更换模型'])"
ab eval "$M.go('更换模型')" >/dev/null
expect "点「更换模型」：到设置「AI 功能」" "!!document.querySelector('.settings[data-tab=\"AI 功能\"]')"
ab eval "document.querySelector('.sb [data-leave]').click()" >/dev/null
expect "（回到列表）" "!document.querySelector('.settings')"
ab eval "delete window.__fakeShell.ai.uses.semanticSearch; window.__fakeShell.ai.models.pop(); true" >/dev/null

ab eval "$M.unspy(); window.__fakeShell.local.mediaHits = {}; Object.assign($L.models.semantic, { state: 'none', on: false, running: false, progress: 0 }); $S.\$('[data-source=x]').click()" >/dev/null
