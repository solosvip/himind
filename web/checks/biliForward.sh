# 网页检查：哔哩哔哩转发的动态（哔哩哔哩这条线第 11 张；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S）。
# 先是转发的人写的那句，下面框着原动态：图文的字和图、视频的封面和标题、专栏照原来的先后；已经删了的写一句。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__bf = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => $$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const box = (el) => el?.getBoundingClientRect();
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const pic = (k, w, h, name) => ({ src: F().picture(k, w, h), width: w, height: h, file: name, state: 'done' });
  const pair = [pic(61, 1600, 1000, '1.webp'), pic(62, 1080, 1440, '2.webp')];
  const from = { name: '编的观星人', avatar: null, published: '2026-12-19T12:00:00Z', text: '', images: [] };
  const originals = {
    pictures: { ...from, url: 'https://t.bilibili.com/900000000000000021', title: '凌晨两点的山顶',
      text: '今晚的银河 #周末去看星星 比上个月亮。\n第二张是手机拍的。', images: pair },
    video: { ...from, url: 'https://www.bilibili.com/video/BV1Look00031', text: '剪了三天，终于能看了',
      card: { title: '在山顶等一整夜，把银河从升起到落下完整拍下来（延时摄影）', url: 'https://www.bilibili.com/video/BV1Look00031',
        cover: pic(63, 1280, 720, '1.webp'), duration: '12:36' } },
    column: { ...from, url: 'https://t.bilibili.com/900000000000000022', title: '第一次拍银河要带什么', text: '三脚架要重。', images: pair,
      body: `三脚架要重，风大的时候轻的会晃。\n\n![图片](${pair[0].src})\n\n## 出发以前\n\n- 快门线\n- 厚衣服\n\n![图片](${pair[1].src})\n\n别忘了充电。` },
    gone: { gone: true, name: '', text: '', images: [] },
  };
  // 照后台的样子加一条转发的动态
  const add = (kind, lead) => {
    const original = originals[kind], shown = original.images[0] ?? original.card?.cover;
    const id = F().add({ authorHandle: '编的望远镜店', lead, wire: {
      source: 'bili', url: 'https://t.bilibili.com/900000000000000031', author_id: '1031', author_name: '编的望远镜店',
      avatar: null, note_count: original.card ? 1 : original.images.length, stats: { likes: 86, replies: 1, reposts: 0, views: null },
      media: shown ? [{ kind: 'image', width: shown.width, height: shown.height, thumb: shown.src }] : [] } });
    const comments = [{ name: '半截铅笔', avatar: null, text: '下次一起去', time: '2026-12-21 上海', self: false }];
    F().putNote({ id, text: lead, images: [], original, comments, total: 1 });
    return id;
  };
  // 从上到下是哪几块
  const blocks = () => [...d('.note-forward').children].map((one) => one.className.split(' ')[0]).join(' ');
  const opened = (url) => F().sent.filter((one) => one.type === 'open' && one.url === url).length;
  // 框里的东西都没伸到框外面，框没伸到这一栏外面
  const inside = () => {
    const frame = box(d('.note-origin')), page = box(d('.note-forward'));
    const out = dd('.note-origin *').filter((one) => !one.closest('.note-track') && box(one).width > 0
      && (box(one).left < frame.left - 0.6 || box(one).right > frame.right + 0.6));
    return out.length === 0 && frame.right <= page.right + 0.6 || JSON.stringify(out.slice(0, 3).map((one) => one.className));
  };
  return { d, dd, box, card, add, blocks, opened, inside };
})();
JS
)" >/dev/null
R=window.__bf

gone=$(ab eval "$R.add('gone', '可惜，原来那条很好')")
column=$(ab eval "$R.add('column', '第一次去的看这篇就够了')")
video=$(ab eval "$R.add('video', '三分四十九秒那里有流星')")
note=$(ab eval "$R.add('pictures', '这张银河值得放大看')")
expect "左栏出来「哔哩哔哩」（检查自己的准备）" "!!$S.\$('.sb-nav [data-source=\"bili\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"bili\"]').click()" >/dev/null
expect "四条转发的动态都在卡片墙里（检查自己的准备）" "[$gone, $column, $video, $note].every((id) => !!$R.card(id))"

ab eval "$R.card($note).click()" >/dev/null
expect "先是转发的话，下面框着原动态，再是收藏于哪天、评论（防：分不清哪句是谁说的）" \
  "$R.blocks() === 'note-author note-text note-origin note-meta note-cmts' && $R.d('.note-forward > .note-text').textContent === '这张银河值得放大看' || $R.blocks()"
check "框里是原作者、哪天发的、标题、字，话题照旧淡一档（防：原动态是谁的看不出来）" \
  "$R.d('.note-origin-name').textContent === '编的观星人' && /12月19日|12-19/.test($R.d('.note-origin-when').textContent)
    && $R.d('.note-origin-title').textContent === '凌晨两点的山顶' && $R.d('.note-origin .note-text').textContent.endsWith('\n第二张是手机拍的。')
    && $R.d('.note-origin .note-topic').textContent === '#周末去看星星' || $R.d('.note-origin').textContent"
check "原动态的图在框里、占满框，翻页点是哔哩哔哩的蓝（防：图跑到最上面，像是转发的人拍的）" \
  "(() => { const frame = $R.box($R.d('.note-origin')), one = $R.box($R.d('.note-frame')), dot = getComputedStyle($R.d('.note-dots [data-on]')).backgroundColor;
    const ok = Math.abs(one.left - frame.left - 16) < 0.6 && Math.abs(frame.right - one.right - 16) < 0.6 && Math.abs(one.width / one.height - 1.6) < 0.01;
    return (ok && $R.dd('.note-slide').length === 2 && dot === 'rgb(0, 174, 236)') || JSON.stringify([frame, one, dot]); })()"
ab eval "$R.d('.note-origin-head').click()" >/dev/null
expect "点原作者那一行，在浏览器里打开原动态（防：点了没反应，找不回原来那条）" "$R.opened('https://t.bilibili.com/900000000000000021') === 1"
ab eval "$R.d('.note-slide button').click()" >/dev/null
expect "点图看大图，原动态的两张一起翻" "$S.\$('.qv:not([data-leaving]) .qv-count')?.textContent === '1 / 2'"
ab eval "document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }))" >/dev/null
expect "Esc 收起看大图，还在这一条" "!$S.\$('.qv') && !!$R.d('.note-forward')"

ab eval "$R.card($video).click()" >/dev/null
expect "原动态是视频：配的那句下面是封面、标题和时长（防：只剩一句话，不知道说的是哪个视频）" \
  "$R.d('.note-origin .note-text')?.textContent === '剪了三天，终于能看了' && $R.d('.note-origin-what').textContent.startsWith('在山顶等一整夜')
    && $R.d('.note-origin-time').textContent === '12:36'
    && Math.abs($R.box($R.d('.note-origin-cover')).width / $R.box($R.d('.note-origin-cover')).height - 16 / 9) < 0.02"
ab eval "document.elementFromPoint($R.box($R.d('.note-origin-cover')).left + 40, $R.box($R.d('.note-origin-cover')).top + 40).click()" >/dev/null
expect "点封面在浏览器里打开那条视频（防：封面点不动）" "$R.opened('https://www.bilibili.com/video/BV1Look00031') === 1"

ab eval "$R.card($column).click()" >/dev/null
expect "原动态是专栏：图夹在段落中间，小标题、列表照排（防：图全堆到一起）" \
  "$R.dd('.note-origin .column-fig').length === 2 && $R.d('.note-origin .md-body h2')?.textContent === '出发以前' && $R.dd('.note-origin .md-list li').length === 2
    && $R.box($R.dd('.column-fig')[0]).bottom < $R.box($R.d('.md-body h2')).top && !$R.d('.note-slide')"

ab eval "$R.card($gone).click()" >/dev/null
expect "原动态已经删了：转发的话照样在，框里写一句（防：空一块，不知道是不是没存好）" \
  "$R.d('.note-origin')?.textContent === '原动态已不可访问' && $R.d('.note-forward > .note-text').textContent === '可惜，原来那条很好'"

ab set viewport 520 700 >/dev/null
for id in $column $video $note; do
  ab eval "$R.card($id)?.click() ?? $S.\$('[aria-label=\"返回列表\"]')?.click()" >/dev/null
  expect "窗口最窄：第 $id 条框里的东西都在框里，框没伸到外面（防：一栏被撑宽）" "!!$R.d('.note-origin') && $R.inside()"
done
ab set viewport 1440 900 >/dev/null
no_page_errors "哔哩哔哩转发的动态"
