# 网页检查：图片文字（图片文字第 01 张；browserCheck.sh 拼进来跑，自己开页，用 open_shell、$S 和 viewerHelpers.js 的 $P、$D）。
# 正文下面「图片文字」一行：没认过的「识别 N 张图片」→「正在识别 几/几」→「几张，多少字」，点开的卡片一张图一段字、没字的那张不列；
# 先露六行、展开全文，单独复制、全部复制，点小图滚回那张图；没认成的写原因、能再点。
# 图上右键「复制图内文字」：没认过的先认这一张、认好自己拷走，认过的直接拷、不再认；评论里的图不在那一行里，右键照样能认；图片页放大看时也有。
# 每个来源都有这一行（图文、专栏、转发、Reddit、公众号、网页）；一次露一张的，点小图由它自己翻过去，计数跟着变。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all&photos=3"
ab eval "$(cat $here/viewerHelpers.js)" >/dev/null
P=window.__qv D=window.__dm W=window.__pw
ab eval "$(cat <<'JS'
window.__pw = (() => {
  const S = window.__shell, P = window.__qv, F = () => window.__fakeShell, made = F().video.pictures;
  const body = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  const row = () => body()?.querySelector('.item-info-row[data-row="picture-text"]') ?? null;
  const cap = () => row()?.querySelector('.pt-cap') ?? null;
  const card = () => row()?.querySelector('.pt-card') ?? null;
  const one = (n) => card()?.querySelectorAll('li')[n] ?? null;
  const lines = () => [...(card()?.querySelectorAll('li') ?? [])]
    .map((li) => (li.querySelector('small')?.textContent ?? '') + '：' + li.querySelector('p').textContent);
  const button = (text, inside = row()) => [...(inside?.querySelectorAll('.button') ?? [])].find((b) => b.textContent === text) ?? null;
  const copied = () => F().sent.filter((m) => m.type === 'copy').map((m) => m.text);
  const inView = (el) => { const r = el.getBoundingClientRect(); return r.top < innerHeight && r.bottom > 70; };
  // 顺着滑的时候一滚菜单就收，等它停下：连着两回在同一个地方
  const still = (el) => { const was = still.at, now = el.getBoundingClientRect().top; still.at = now; return was === now; };
  const go = (source, id) => { S.$(`.sb-nav [data-source="${source}"]`).click(); return id; };
  const open = (id) => S.$(`.list-pane [data-item-id="${id}"]`)?.click();
  const first = (source) => F().items.find((it) => it.source === source).id;
  const names = ['1.webp', '2.webp', '3.webp'];
  const colors = ['#a65b7f', '#5b7fa6', '#7fa65b'];
  const shots = () => names.map((file, k) => ({ kind: 'image', file, state: 'done', link: null, width: 900, height: 600, src: P.pic(900, 600, colors[k]) }));
  // 一条三张图的推文，底下一条带图的评论
  const tweet = () => {
    const id = F().add({ authorHandle: 'trail_fan', lead: '周末路线图' }), it = F().items.find((x) => x.id === id);
    const { url, author_handle, author_name, published_at } = it;
    const post = (n, text, media) => ({ id: n, url, author_handle, author_name, text, published_at, quote: [], media });
    const reply = { post: post('9', '返程的时刻表', [{ ...shots()[0], file: '9.webp' }]), by_author: false, replies: [] };
    F().setDetail(id, { id, source: 'x', url: it.url, saved_at: it.saved_at, file: '/Users/me/himind资料库/收藏/X/@trail_fan/内容.md',
      root: post('1', '周末路线图', shots()), thread: [], comments: [reply] });
    return id;
  };
  // 哔哩哔哩的三种：专栏、图文、转发的动态
  const bili = (lead, more) => {
    const images = shots().map(({ kind: _, link: __, ...one }) => one);
    const id = F().add({ authorHandle: '编的木匠', lead, wire: {
      source: 'bili', url: 'https://t.bilibili.com/900000000000000041', author_id: '1041', author_name: '编的木匠', avatar: null, note_count: 3,
      stats: { likes: 8, replies: 0, reposts: 0, views: null }, media: [{ kind: 'image', width: 900, height: 600, thumb: images[0].src }] } });
    F().putNote({ id, text: '桌子贴着墙做。', images, comments: [], total: 0, ...more(images) });
    return list(id, images);
  };
  // 没编详情的来源：后台的名单另外写
  const list = (id, from = shots()) => ((made.lists[id] = from.map(({ file, src }) => ({ file, src }))), id);
  const stops = Array.from({ length: 12 }, (_, k) => `第 ${k + 1} 站 山脚到营地`).join('\n');
  made.words = { '1.webp': stops, '2.webp': 'Trail map\n12.4 km', '3.webp': '', '9.webp': '末班车 18:40' };
  return { made, body, row, cap, card, one, lines, button, copied, inView, still, go, open, first, tweet, bili, list };
})();
window.__pwTweet = window.__pw.tweet(); true
JS
)" >/dev/null

# —— 一条推文：认、展开、复制
ab eval "$W.go('x'); $P.openRow(window.__pwTweet); true" >/dev/null
expect "正文下面有「图片文字」一行：三张都没认过，写「识别 3 张图片」（防：认图只藏在右键里；评论里的图也数进去）" \
  "$W.cap()?.textContent === '识别 3 张图片' && $W.row().querySelector('.item-info-label, dt, span')?.textContent === '图片文字'"
ab eval "$pace.hold('pictures'); $W.cap().click(); true" >/dev/null
expect "在认：写第几张、点不动（防：点了没动静，以为没点上又点一遍）" "$W.cap()?.textContent === '正在识别 1/3' && $W.cap().getAttribute('aria-busy') === 'true'"
ab eval "$pace.release('pictures'); true" >/dev/null
expect "认好了：几张有字、一共多少字，没字的那张不算" "$W.cap()?.textContent === '2 张，113 字' && !$W.card()"
check "只叫后台认了一回，就这三张" "JSON.stringify($W.made.asked) === JSON.stringify([{ id: window.__pwTweet, files: ['1.webp', '2.webp', '3.webp'] }])"
ab eval "$W.cap().click(); true" >/dev/null
expect "点开：一张图一段字，写着图几（防：几张的字混成一团）" \
  "$W.cap().getAttribute('aria-expanded') === 'true' && $W.lines().length === 2 && $W.lines()[0].startsWith('图 1：第 1 站') \
    && $W.lines()[1] === '图 2：Trail map\n12.4 km'"
check "长的先露六行，短的全露（防：一张截图几百行，把评论推到看不见）" \
  "(() => { const [a, b] = [0, 1].map((n) => $W.one(n).querySelector('p')), six = 6 * parseFloat(getComputedStyle(a).lineHeight);
    return a.scrollHeight > a.clientHeight + 20 && Math.abs(a.clientHeight - six) < 2
      && b.scrollHeight <= b.clientHeight + 1 && !!$W.button('展开全文', $W.one(0)) && !$W.button('展开全文', $W.one(1)); })()"
ab eval "$W.button('展开全文', $W.one(0)).click(); true" >/dev/null
expect "展开全文：都看得到，按钮换成「收起」" "(() => { const p = $W.one(0).querySelector('p'); return p.scrollHeight <= p.clientHeight + 1 && !!$W.button('收起', $W.one(0)); })()"
ab eval "$W.one(1).querySelector('[aria-label=\"复制\"]').click(); true" >/dev/null
expect "一张单独复制：只拷这一张的" "$W.copied().at(-1) === 'Trail map\n12.4 km' && $P.last() === '已复制'"
ab eval "$W.button('全部复制').click(); true" >/dev/null
expect "全部复制：写明哪段是图几（防：拷出来分不清哪张图的）" "$W.copied().at(-1).startsWith('图 1\n第 1 站') && $W.copied().at(-1).endsWith('\n\n图 2\nTrail map\n12.4 km')"
ab eval "$W.one(1).querySelector('.pt-thumb').click(); true" >/dev/null
expect "点小图：滚回正文里那张图，停在中间" "$W.still($P.zooms()[1]) && $W.inView($P.zooms()[1])"

# —— 图上右键
check "在认过的那张上点右键（检查自己的准备）" "$D.right($P.zooms()[1])"
ab eval "$D.pick('复制图内文字'); true" >/dev/null
expect "认过的直接拷走，不再认一遍（防：每拷一次都重新认）" "$W.copied().at(-1) === 'Trail map\n12.4 km' && $P.last() === '已复制图内文字' && $W.made.asked.length === 1"
check "在没字的那张上点右键（检查自己的准备）" "$D.right($P.zooms()[2])"
expect "没字的那张写「图内没有文字」、点不动（防：拷走一段空的）" \
  "(() => { const it = $D.menus()[0]?.querySelectorAll('.menu-item')[1]; return it?.textContent === '图内没有文字' && it.disabled; })()"
ab eval "$D.esc(); true" >/dev/null
expect "评论里的那张图画出来了（检查自己的准备）" "$P.zooms().length === 4"
check "在评论里的图上点右键（检查自己的准备）" "$D.right($P.zooms()[3])"
ab eval "$D.pick('复制图内文字'); true" >/dev/null
expect "没认过的：先认这一张，认好了自己拷走（防：还要再点一回）" "$W.made.asked.at(-1).files.join() === '9.webp' && $W.copied().at(-1) === '末班车 18:40'"

# —— 没认成
ab eval "window.__pwBad = $W.tweet(); $W.made.failure = '图片无法读取'; true" >/dev/null
expect "又存了一条（检查自己的准备）" "!!$P.rowOf(window.__pwBad)"
ab eval "$P.openRow(window.__pwBad); true" >/dev/null
expect "打开它（检查自己的准备）" "$W.cap()?.textContent === '识别 3 张图片'"
ab eval "$W.cap().click(); true" >/dev/null
expect "没认成：写几张、为什么，给「重新识别」（防：一直转，或者悄悄当成没有字）" \
  "$W.cap()?.textContent === '重新识别 3 张图片' && $W.row().querySelector('.pt-note')?.textContent === '3 张未能识别：图片无法读取'"
ab eval "$W.made.failure = null; $W.cap().click(); true" >/dev/null
expect "再点就好了，原因收走" "$W.cap()?.textContent === '2 张，113 字' && !$W.row().querySelector('.pt-note')"

# —— 图片页：放大看着的那张
ab eval "window.__pwPhoto = $W.list($W.first('image')); $W.made.lists[window.__pwPhoto].length = 1; $W.go('image'); true" >/dev/null
expect "图片页画出来了（检查自己的准备）" "!!$S.\$('.list-pane [data-item-id=\"' + window.__pwPhoto + '\"]')"
ab eval "$W.open(window.__pwPhoto); true" >/dev/null
expect "放大了（检查自己的准备）" "!!$S.\$('.photo-big[data-role=on] .photo-pic img')"
check "在放大的图上点右键（检查自己的准备）" "$D.right($S.\$('.photo-big[data-role=on] .photo-pic img'))"
ab eval "$D.pick('复制图内文字'); true" >/dev/null
expect "先认、再拷走；没有那一行可看，提示条不给「查看」（防：图片页里点了没反应，01-02 真出过）" \
  "$W.copied().at(-1).startsWith('第 1 站') && $P.last() === '已复制图内文字' \
    && ![...$S.\$\$('.toast:not([data-leaving])').at(-1).querySelectorAll('button')].some((b) => b.textContent === '查看')"

# —— 别的来源都有这一行
for source in xhs ins reddit wechat web; do
  ab eval "window.__pwId = $W.list($W.first('$source')); $W.go('$source'); true" >/dev/null
  expect "$source 的列表出来了（检查自己的准备）" "!!$S.\$('.list-pane [data-item-id=\"' + window.__pwId + '\"]')"
  ab eval "$W.open(window.__pwId); true" >/dev/null
  expect "$source 的详情也有「图片文字」一行（防：新来源忘了接）" "$W.cap()?.textContent === '识别 3 张图片'"
done

# —— 哔哩哔哩：专栏滚回去，图文、转发的由轮播自己翻
ab eval "window.__pwColumn = $W.bili('专栏一篇', (all) => ({ body: all.map((one, k) => '第 ' + (k + 1) + ' 步。\n\n![图片](' + one.src + ')').join('\n\n') }));
  window.__pwNote = $W.bili('图文一条', () => ({}));
  const from = { gone: false, name: '编的观星人', avatar: null, published: '2026-12-19T12:00:00Z', url: 'https://t.bilibili.com/900000000000000042' };
  window.__pwForward = $W.bili('转发一条', (images) => ({ images: [], original: { ...from, title: '', text: '银河', images } }));
  $W.go('bili'); true" >/dev/null
for one in Column Note Forward; do
  expect "$one 在列表里（检查自己的准备）" "!!$S.\$('.list-pane [data-item-id=\"' + window.__pw$one + '\"]')"
  ab eval "$W.open(window.__pw$one); true" >/dev/null
  expect "$one 也有这一行" "$W.cap()?.textContent === '识别 3 张图片'"
  ab eval "$W.cap().click(); true" >/dev/null
  expect "$one 认好了" "$W.cap()?.textContent === '2 张，113 字'"
  ab eval "$W.cap().click(); true" >/dev/null
  expect "$one 点开了（检查自己的准备）" "$W.lines().length === 2"
  ab eval "$W.one(1).querySelector('.pt-thumb').click(); true" >/dev/null
  if [[ $one == Column ]]; then
    expect "专栏：滚回夹在段落里的第二张图" "$W.inView($W.body().querySelectorAll('.column-fig')[1])"
  else
    expect "$one：轮播翻到第二张，计数跟着变、框没被推歪（防：图翻过去了，还写着 1/3）" \
      "$W.body().querySelector('.note-count').textContent === '2/3' && $W.body().querySelector('.note-frame').scrollLeft === 0 \
       && $W.inView($W.body().querySelector('.note-frame'))"
  fi
done
