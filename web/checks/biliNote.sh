# 网页检查：哔哩哔哩的动态、专栏打开以后的评论（哔哩哔哩这条线第 09 张；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S）。
# 置顶的标「置顶」、UP 主回的标「UP 主」；评论里的图一格格排着、点开看大图；存下的回复缩在被回的那条下面；没存下来的写还有几条；
# 标题写一共多少条、存了多少条。没有评论的不露这一块。
# 没有图的动态：字写在卡片上图那一块里；没有标题的点开不把正文当大标题再写一遍（待定第 254 张）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__bn = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => $$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const box = (el) => el?.getBoundingClientRect();
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const pic = (k, w, h, name) => ({ src: F().picture(k, w, h), width: w, height: h, file: name, state: 'done' });
  const said = `今晚八点抬头往东南看，最亮的那颗是木星。\n${'编的一段很长的话，讲的是怎么找到它旁边的土星，'.repeat(4)}`;
  const comments = [
    { name: '编的 UP 主', avatar: null, text: '木料尺寸写在第三张图里了 [doge]', time: '2026-12-20 杭州', likes: 126, self: true, pinned: true },
    { name: '刨花飞舞', avatar: null, text: '照着做了一个，榫头紧了半毫米，\n泡了一夜才敲进去。', time: '2026-12-21 上海', likes: 34, self: false, more: 5,
      images: [pic(81, 1200, 1600, '3.webp'), pic(82, 1600, 1200, '4.webp')],
      replies: [
        { name: '编的 UP 主', avatar: null, text: '第一次做成这样很好了', time: '2026-12-21 杭州', likes: 8, self: true },
        { name: '半截铅笔', avatar: null, text: '回复 @刨花飞舞 :紧了好，松了才麻烦', time: '2026-12-22 成都', self: false }] },
    { name: '没带工具', avatar: null, text: '', time: '2026-12-22', self: false, images: [pic(83, 900, 900, '5.webp')] },
    { name: '晚点再看', avatar: null, text: '先收藏', time: '2026-12-23 北京', self: false, more: 1 },
  ];
  // 照后台的样子加一条哔哩哔哩动态：一行只写几张图、配图是第一张；详情给两张图、文字、评论
  const add = (lead, given) => {
    const id = F().add({ authorHandle: '编的 UP 主', lead, wire: {
      source: 'bili', url: 'https://www.bilibili.com/opus/900000000000000009', author_id: '1009', author_name: '编的 UP 主',
      avatar: null, note_count: given.images?.length ?? 2, stats: { likes: 3400, replies: 61, reposts: 5, views: null },
      media: given.images ? [] : [{ kind: 'image', width: 1200, height: 1600, thumb: F().picture(80, 1200, 1600) }] } });
    F().putNote({ id, text: '小凳子做完了，图纸在第三张', images: [pic(80, 1200, 1600, '1.webp'), pic(84, 1600, 1200, '2.webp')], ...given });
    return id;
  };
  // 没有图的那张卡片：字在图那一块里、靠左下、最多四行、不压着右上角的星；图那一块和有图的一样大；底下只有谁和什么时候
  const words = (id, other) => {
    const near = (a, b) => Math.abs(a - b) < 0.6, one = card(id), room = one.querySelector('.card-img'), said = one.querySelector('.card-words');
    const [a, b, c, meta] = [room, card(other).querySelector('.card-img'), said, one.querySelector('.card-meta')].map(box);
    const line = parseFloat(getComputedStyle(said).lineHeight), star = box(one.querySelector('.card-star'));
    const wrong = {
      '图那一块和旁边有图的不一样大': !near(a.width, b.width) || !near(a.height, b.height),
      '还画着空的图、播放圆': Boolean(one.querySelector('.picture, .card-play, .card-dur, .card-count')),
      '底下又写了一遍': Boolean(one.querySelector('.card-title')),
      '字没有离边 16': !near(c.left - a.left, 16) || !near(a.right - c.right, 16) || !near(a.bottom - c.bottom, 16),
      '字不是四行': !near(c.height, line * 4),
      '字压着星': !star || c.top < star.bottom,
      '谁和什么时候那一行离得不对': !near(meta.top - a.bottom, 8) || !near(box(one).bottom, meta.bottom),
    };
    const found = Object.keys(wrong).filter((key) => wrong[key]);
    return found.length === 0 || JSON.stringify({ found, room: [a.width, a.height], said: [c.left - a.left, c.top - a.top, c.height], star: star?.bottom });
  };
  // 第几条评论（回复不算）；它下面的第几条回复
  const top = (n) => dd('.note-cmts > .note-cmt')[n];
  const reply = (n, k) => [...top(n).querySelectorAll('.note-replies > .note-cmt')][k];
  const text = (el, sel) => el?.querySelector(`:scope > .note-cmt-body ${sel}`)?.textContent ?? '';
  // 名字那一行上的小标，照先后（回复里的不算）
  const marks = (el) => [...el.querySelectorAll(':scope > .note-cmt-body > .note-cmt-name > :not(:first-child)')].map((one) => one.textContent);
  // 停稳了量：头像、名字、下面几条回复、「另有」那一行、图，各在哪
  const layout = () => {
    const near = (a, b) => Math.abs(a - b) < 0.6, L = (el) => box(el).left, mid = (el) => (box(el).top + box(el).bottom) / 2;
    const [first, second, third, last] = [0, 1, 2, 3].map(top), face = (el) => el.querySelector('.avatar'), name = (el) => el.querySelector('.note-cmt-name');
    const more = (el) => el.querySelector(':scope > .note-cmt-body > .note-more'), pics = [...second.querySelectorAll('.note-cmt-pic')].map(box);
    const tag = first.querySelector('.note-pinned'), body = L(name(second)), under = [reply(1, 0), reply(1, 1)];
    const wrong = {
      '一条条的头像左边不齐': ![second, third, last].every((el) => near(L(face(el)), L(face(first))) && near(box(face(el)).width, 40)),
      '回复的头像没缩到被回的那条的字下面': !under.every((el) => near(L(face(el)), body) && near(box(face(el)).width, 20)),
      '回复的头像和名字不在一条线上': !under.every((el) => near(mid(face(el)), mid(name(el)))),
      '「另有」那一行没和回复、没和字对齐': !near(L(more(second)), body) || !near(L(more(last)), body),
      '小标和名字不在一条线上': !near(mid(tag), mid(tag.previousElementSibling)) || !near(mid(tag), mid(tag.parentElement.firstElementChild)),
      '图不是一样大的方格': !pics.every((r) => near(r.width, 120) && near(r.height, 120)) || !near(pics[0].left, body),
      '两张图没排在一行、隔得不对': !near(pics[0].top, pics[1].top) || !near(pics[1].left - pics[0].right, 6),
      '伸到这一栏外面': dd('.note-cmt').some((el) => box(el).right > box(d('.note-cmts')).right + 0.6),
    };
    const found = Object.keys(wrong).filter((key) => wrong[key]);
    return found.length === 0 || JSON.stringify({ found, body, faces: under.map((el) => [L(face(el)), mid(face(el)), mid(name(el))]),
      pics: pics.map((r) => [r.left, r.top, r.width]) });
  };
  return { d, dd, box, card, comments, add, top, reply, text, marks, layout, words, said };
})();
JS
)" >/dev/null
N=window.__bn

plain=$(ab eval "$N.add('没有评论的那条', {})")
words=$(ab eval "$N.add($N.said, { text: $N.said, images: [] })")
note=$(ab eval "$N.add('做一只小凳子', { comments: $N.comments, total: 61 })")
expect "左栏出来「哔哩哔哩」（检查自己的准备）" "!!$S.\$('.sb-nav [data-source=\"bili\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"bili\"]').click()" >/dev/null
expect "几条动态都在卡片墙里（检查自己的准备）" "!!$N.card($plain) && !!$N.card($note) && !!$N.card($words)"
check "顶上写「全部内容」（防：写成「全部视频」，里面还有动态和专栏）" "$S.title() === '全部内容' || $S.title()"

ab eval "window.__fakeShell.mark([$words], { starred: true })" >/dev/null
expect "没有图的动态：字写在图那一块里，和旁边的一样大，底下不再写一遍，不压着星（防：一块空的浅灰，像图没加载出来）" "$N.words($words, $plain)"
ab set viewport 1100 900 >/dev/null
expect "换个窗口宽：列宽变了还是对得齐" "$N.words($words, $plain)"
ab set viewport 1440 900 >/dev/null
ab eval "$N.card($words).click()" >/dev/null
expect "没有标题的动态：点开只有正文，照原样分行（防：同一段字先当大标题写一遍）" \
  "$N.d('.note-text')?.textContent === $N.said && !$N.d('.note-title') && $N.dd('.note-slide').length === 0"
ab set viewport 1100 900 >/dev/null
expect "没有图的动态：宽窗口里字停在正中一栏（防：照左图右字排，字挤在左边、右边空一大片）" \
  "(() => { const a = $N.box($N.d('.note-text')), b = $N.box($S.\$('.detail-pane')), sides = [a.left - b.left, b.right - a.right];
    return (Math.abs(sides[0] - sides[1]) < 1 && a.width > 600) || JSON.stringify([...sides, a.width]); })()"
ab set viewport 1440 900 >/dev/null

ab eval "$N.card($plain).click()" >/dev/null
expect "没存到评论的：字和图照常，评论那一块不出来（防：写着「共 0 条评论」）" \
  "$N.d('.note-title')?.textContent === '没有评论的那条' && $N.d('.note-text')?.textContent.startsWith('小凳子做完了') && $N.dd('.note-slide').length === 2 \
  && !$N.d('.note-cmts')"

ab eval "$N.card($note).click()" >/dev/null
expect "评论的标题写一共多少条，旁边写存了多少条，回复也算（防：61 条只存了 6 条，看着像全在）" \
  "$N.d('.note-cmts-h')?.textContent === '共 61 条评论' && $N.d('.note-cmts-kept')?.textContent === '已保存 6 条'"
check "置顶的排最前，标「UP 主」「置顶」；别人的不标（防：写成「作者」；分不出哪条是 UP 主说的）" \
  "(() => { const got = [0, 1, 2, 3].map((n) => $N.marks($N.top(n)).join()); return got.join('/') === 'UP 主,置顶///' || got.join('/'); })()"
check "回复挂在被回的那条下面，UP 主回的也标（防：回复当成不相干的一条，看不出在回谁）" \
  "$N.dd('.note-cmts > .note-cmt').length === 4 && $N.text($N.reply(1, 0), '.note-cmt-text') === '第一次做成这样很好了' \
  && $N.marks($N.reply(1, 0)).join() === 'UP 主' && $N.marks($N.reply(1, 1)).length === 0 && $N.top(1).querySelectorAll('.note-replies .note-cmt').length === 2"
check "没存下来的回复写还有几条，都存了的不写（防：以为楼里只有这两句）" \
  "$N.dd('.note-more').map((one) => one.textContent).join('/') === '另有 5 条回复未保存/另有 1 条回复未保存' && !$N.top(0).querySelector('.note-more')"
check "没人点赞的不写 0，只有图的那条没有空的一行字（防：一排 0；名字和图之间空一截）" \
  "!$N.top(2).querySelector('.note-likes') && !$N.top(2).querySelector('.note-cmt-text') && $N.top(0).querySelector('.note-likes')?.textContent === '126'"
check "字照原样分行（防：两行挤成一行）" \
  "(() => { const one = $N.top(1).querySelector('.note-cmt-text'), line = parseFloat(getComputedStyle(one).lineHeight);
    return Math.abs(one.offsetHeight - line * 2) < 1 || JSON.stringify([one.offsetHeight, line]); })()"
expect "头像、回复、图、小标都对得齐（防：回复没缩进去，「另有」那一行歪一截）" "$N.layout()"

ab eval "$N.top(1).querySelectorAll('.note-zoom')[1].click()" >/dev/null
expect "点评论里的第二张图：看大图开着，是这条评论的两张（防：和正文的图混在一起翻）" \
  "$S.\$('.qv:not([data-leaving]) .qv-count')?.textContent === '2 / 2'"
# 键按在看大图里（和真按键一样，它自己收掉，不再往外传给详情）
ab eval "document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }))" >/dev/null
expect "Esc 收起看大图，还在这一条" "!$S.\$('.qv') && $N.d('.note-cmts-h')?.textContent === '共 61 条评论'"

ab set viewport 520 700 >/dev/null
expect "窗口最窄：还是对得齐，不伸到外面（防：图和回复把一栏撑宽）" "$N.d('.note-cmts') !== null && $N.layout()"
no_page_errors "哔哩哔哩的评论"
