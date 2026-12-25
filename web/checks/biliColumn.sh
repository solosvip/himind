# 网页检查：哔哩哔哩的专栏打开以后像一篇文章（哔哩哔哩这条线第 07 张；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S）。
# 图夹在段落中间、占好自己的大小、窄图不拉大，点开看大图一篇的图一起翻；小标题、列表、引用、代码、链接照排；评论在最下面。
# 动态还是图在上、字在下。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__bc = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => $$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const box = (el) => el?.getBoundingClientRect();
  const card = (id) => $(`.list-pane [data-item-id="${id}"]`);
  const pic = (k, w, h, name) => ({ src: F().picture(k, w, h), width: w, height: h, file: name, state: 'done' });
  const images = () => [pic(71, 1500, 1000, '1.webp'), pic(72, 1080, 1440, '2.webp'), pic(73, 240, 160, '3.webp'),
    { src: 'https://127.0.0.1:9/gone.jpg', width: 1600, height: 900, file: '4.webp', state: 'gone' }];
  const body = (all) => [
    '阳台只有三平米，桌子得贴着墙做，不然门打不开。先把尺寸量准：', `![图片](${all[0].src})`,
    '## 先画再锯', '桌面高 72 厘米，抽屉留在右手边。要用到的：',
    '- 桐木板两块\n    - 一块做桌面\n- 角铁四个', `![图片](${all[1].src})`,
    '> 墙不平的话，先垫一条木条。', '```python\nwidth = 118 - 2\nprint(width)\n```',
    '图纸在[编的图纸](https://example.com/plan)里。小零件长这样：', `![图片](${all[2].src})`, `![图片](${all[3].src})`,
    '装完坐了一个月，没有晃。',
  ].join('\n\n');
  // 照后台的样子加一条哔哩哔哩图文：column 是专栏（带正文），不然是动态
  const add = (lead, column) => {
    const all = images();
    const id = F().add({ authorHandle: '编的木匠', lead, wire: {
      source: 'bili', url: 'https://www.bilibili.com/opus/900000000000000011', author_id: '1011', author_name: '编的木匠',
      avatar: null, note_count: all.length, stats: { likes: 6820, replies: 3, reposts: 1, views: null },
      media: [{ kind: 'image', width: 1500, height: 1000, thumb: all[0].src }] } });
    F().putNote({ id, text: '阳台只有三平米，桌子得贴着墙做。', images: all, ...(column ? { body: body(all) } : {}),
      comments: [{ name: '编的木匠', avatar: null, text: '尺寸写错了一处，已经改了', time: '2026-12-20 杭州', self: true }], total: 3 });
    return id;
  };
  // 正文从上到下是什么：字、图、小标题……
  const order = () => [...dd('.md-body > *'), ...dd('.md-sec > *')].filter((one) => !one.matches('.md-sec'))
    .map((one) => (one.querySelector('.column-fig') ? '图' : one.tagName === 'P' ? '字' : one.className.split(' ')[0] || one.tagName)).join(' ');
  const figs = () => dd('.column-fig');
  // 打开以后有没有闪过一下「图在上、字在下」
  const watch = () => {
    window.__bcFlash = 0;
    new MutationObserver(() => { if (d('.note-slide')) window.__bcFlash += 1; }).observe($('.detail-pane'), { childList: true, subtree: true });
  };
  return { d, dd, box, card, add, order, figs, watch };
})();
JS
)" >/dev/null
C=window.__bc

plain=$(ab eval "$C.add('做好的那天拍的', false)")
column=$(ab eval "$C.add('把三平米的阳台改成工作间', true)")
expect "左栏出来「哔哩哔哩」（检查自己的准备）" "!!$S.\$('.sb-nav [data-source=\"bili\"]')"
ab eval "$S.\$('.sb-nav [data-source=\"bili\"]').click()" >/dev/null
expect "专栏和动态都在卡片墙里（检查自己的准备）" "!!$C.card($column) && !!$C.card($plain)"
ab eval "$C.watch(); $C.card($column).click()" >/dev/null
expect "字和图照原来的先后，图夹在段落中间，小标题、列表、引用、代码照排（防：图全堆到最上面，「下面这张」找不到是哪张）" \
  "$C.order() === '字 图 H2 字 md-list 图 md-quote md-code 字 图 图 字' || $C.order()"
check "打开的时候没先闪一下「图在上、字在下」（防：版面跳一下）" "window.__bcFlash === 0 && !$C.d('.note-detail') || window.__bcFlash"
check "开头是作者、专栏、收藏于哪天、几分钟读完，下面大标题（防：看不出是谁写的）" \
  "/编的木匠·专栏·收藏于 .+·约 1 分钟读完\$/.test($C.d('.rd-meta').textContent) && $C.d('.rd-title').textContent === '把三平米的阳台改成工作间' \
  || $C.d('.rd-meta').textContent"
expect "图占满这一栏、照自己的比例；窄的照自己那么宽，不拉大（防：小图标糊成一大片）" \
  "(() => { const [a, b, c] = $C.figs().map($C.box), wide = $C.box($C.d('.md-body')).width;
    const ok = (r, w, ratio) => Math.abs(r.width - w) < 0.6 && Math.abs(r.width / r.height - ratio) < 0.01;
    return (ok(a, wide, 1.5) && ok(b, wide, 0.75) && ok(c, 240, 1.5)) || JSON.stringify([wide, a, b, c]); })()"
check "图上面离字 16、下面至少 20（防：图和字贴在一起）" \
  "(() => { const f = $C.box($C.figs()[0]), up = f.top - $C.box($C.dd('.md-body > *')[0]).bottom, down = $C.box($C.d('.md-sec h2')).top - f.bottom;
    return (Math.abs(up - 16) < 0.6 && down >= 20) || JSON.stringify([up, down]); })()"
expect "原网站拿不到的那张：占着原来的大小，写「原图已不可访问」（防：一块空白，不知道是不是坏了）" \
  "(() => { const one = $C.figs()[3], r = $C.box(one);
    return one.textContent === '原图已不可访问' && Math.abs(r.width / r.height - 16 / 9) < 0.01 || one.textContent; })()"
ab eval "$C.d('.md-body .md-link').click()" >/dev/null
expect "正文里的链接用浏览器打开（防：点了没反应）" \
  "window.__fakeShell.sent.filter((one) => one.type === 'open' && one.url === 'https://example.com/plan').length === 1"
check "评论在正文下面，UP 主说的标着（防：换了排法评论没了）" \
  "$C.d('.note-cmts-h').textContent === '共 3 条评论' && $C.d('.note-self').textContent === 'UP 主' \
  && $C.box($C.d('.note-cmts')).top > $C.box($C.d('.md-body')).bottom"

ab eval "$C.figs()[1].querySelector('button').click()" >/dev/null
expect "点第二张图：看大图，一篇的图一起翻（防：只能看这一张）" "$S.\$('.qv:not([data-leaving]) .qv-count')?.textContent === '2 / 4'"
ab eval "document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }))" >/dev/null
expect "Esc 收起看大图，还在这一篇" "!$S.\$('.qv') && !!$C.d('.note-column')"

ab set viewport 520 700 >/dev/null
expect "窗口最窄：图跟着变窄，不伸到外面（防：一栏被图撑宽）" \
  "(() => { const wide = $C.box($C.d('.md-body')), all = $C.figs().map($C.box);
    return all.length === 4 && all.every((one) => one.right <= wide.right + 0.6) && Math.abs(all[0].width - wide.width) < 0.6; })()"
ab set viewport 1440 900 >/dev/null
ab eval "$C.card($plain).click()" >/dev/null
expect "动态照旧图在上、字在下（防：动态也排成文章）" "$C.dd('.note-slide').length === 4 && !$C.d('.note-column') && !!$C.d('.note-text')"
no_page_errors "哔哩哔哩的专栏"
