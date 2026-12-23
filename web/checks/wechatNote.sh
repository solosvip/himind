# 网页检查：公众号的小绿书单独成一类（公众号这条线第 08、19 张；browserCheck.sh 拼进来跑，自己开页、用 browserCheck.sh 里的 open_shell 和 $S）。
# 后台把小绿书存进自己的来源 wxnote，一行只写摘要和几张图（note_count），不写原版；侧栏紧挨在公众号下面、图标是一本翻开的书，
# 列表是小红书那样的卡片墙，点开是图文详情（图在上、字在下，一次翻一张，翻页点是微信绿），图和字跟后台要（/v1/items/note）。
# 公众号里不再有小绿书，普通文章照旧点开是原版。插件提示里「在 himind 里看」的链接写的是公众号，要照后台说的去小绿书。
# 等后台回话才画出来的一律用 expect。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell "?sources=all"
ab eval "$(cat <<'JS'
window.__wn = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const goSource = (id) => { $(`.sb-nav [data-source="${id}"]`).click(); return true; };
  const row = (id) => $(`.list-pane [data-row=article][data-item-id="${id}"]`);
  const card = (id) => $(`.list-pane .note-card[data-item-id="${id}"]`);
  const open = (id) => { (card(id) ?? row(id)).click(); return true; };
  // 详情里眼前那一份（换一条时旧的那份 detail-ghost 盖在原处淡出，不算）
  const d = (sel) => $(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const dd = (sel) => $$(`.detail-pane .detail-body:not(.detail-ghost) ${sel}`);
  const kind = () => $('.detail-pane')?.dataset.kind ?? '';
  const icon = (id) => $(`.sb-nav [data-source="${id}"] svg`)?.innerHTML ?? '';
  const dot = () => { const on = d('.note-dots > i[data-on]'); return on ? getComputedStyle(on).backgroundColor : ''; };
  // 照后台的样子加一条小绿书：来源 wxnote，只写摘要、几张图、列表那张缩略图，不写 note（那是检查里假外框给小红书、Instagram 的整份卡片数据）
  const addPictures = () => {
    const base = F().items.find((one) => one.source === 'wechat' && !one.trashed);
    const pic = (k) => F().picture(k, 1080, 1440);
    const id = F().add({ authorHandle: base.author_handle, lead: '周末', wire: {
      source: 'wxnote', url: 'https://mp.weixin.qq.com/s/FakePicture01', author_id: base.author_id, author_name: base.author_name, avatar: base.avatar,
      summary: '周末去看海。 第二行', note_count: 2, media: [{ kind: 'image', width: 1080, height: 1440, thumb: pic(3) }] } });
    F().putNote({ id, text: '周末去看海。\n第二行', images: [{ src: pic(3), width: 1080, height: 1440, file: '1.webp', state: 'done' },
      { src: pic(4), width: 1080, height: 1440, file: '2.webp', state: 'done' }], comments: [] });
    return id;
  };
  return { goSource, row, card, open, d, dd, kind, icon, dot, addPictures };
})();
JS
)" >/dev/null
N=window.__wn

expect "侧栏里有公众号（来源名单从后台回来才画）" "!!document.querySelector('.sb-nav [data-source=wechat]')"
check "还没存过小绿书：侧栏里没有小绿书（防：空着的一类也列出来）" "!$S.sources().includes('wxnote')"
pictures=$(ab eval "$N.addPictures()")
expect "存了一条小绿书：侧栏多一项「小绿书」，紧挨在公众号下面（防：排到最后，或者还混在公众号里）" \
  "$S.sources().indexOf('wxnote') === $S.sources().indexOf('wechat') + 1 && $S.\$('.sb-nav [data-source=wxnote]').textContent.includes('小绿书')"
check "小绿书的图标是一本翻开的书，和别的来源图标一样粗（防：没画上、借了公众号的气泡）" \
  "$N.icon('wxnote').includes('M12 6.8c-1.9-1.4-4.4-2.1-7.6-2.1') && $N.icon('wxnote') !== $N.icon('wechat')"

ab eval "$N.goSource('wxnote')" >/dev/null
expect "小绿书是卡片墙，标题「全部小绿书」，卡片上有标题（防：照公众号文章那样一行一行）" \
  "$S.title() === '全部小绿书' && !!$N.card($pictures) && $N.card($pictures).textContent.includes('周末') && !$N.row($pictures)"
ab eval "$N.open($pictures)" >/dev/null
expect "点开小绿书是图文详情，不是公众号原版（防：照原版画、显示「未保存原版，当前显示正文」）" \
  "!!$N.d('.note-detail') && !$N.d('.original-page') && $N.kind() === 'media'"
expect "图是后台给的两张、能一张张翻，「1/2」（防：只画列表那一张缩略图、图文详情没要到）" \
  "$N.dd('.note-slide').length === 2 && $N.d('.note-count')?.textContent === '1/2'"
expect "标题是那一行的标题，正文照原样分行（防：标题空着、字挤成一行）" \
  "$N.d('.note-title')?.textContent === '周末' && $N.d('.note-text')?.textContent === '周末去看海。\n第二行'"
check "图下面的翻页点，亮着那一颗是微信绿（防：照小红书的红）" "$N.dot() === 'rgb(7, 193, 96)'"
check "详情顶上有「在浏览器打开原文」，作者那一行不再另放一颗（防：图文详情里去不了微信；同一个动作两颗按钮）" \
  "!![...document.querySelectorAll('.detail-pane .tb-right button')].find((b) => b.getAttribute('aria-label')?.startsWith('在浏览器打开')) \
    && !$N.d('.note-author')?.textContent.includes('打开原文')"

# —— 公众号里不再有小绿书，普通文章照旧是原版
ab eval "$N.goSource('wechat')" >/dev/null
expect "公众号列表里没有这条小绿书（防：两边都列）" "$S.title() === '全部文章' && !!document.querySelector('.list-pane [data-row=article]') && !$N.row($pictures)"
other=$(ab eval "window.__fakeShell.items.find((one) => one.source === 'wechat' && !one.trashed && !one.note_count).id")
ab eval "$N.open($other)" >/dev/null
expect "点开一篇普通公众号文章：照旧是原版（防：整个公众号都换成图文详情）" "!!$N.d('.original-page') && !$N.d('.note-detail') && $N.kind() === 'page'"

# —— 插件提示里「在 himind 里看」：链接上写的是公众号（插件只认平台），照后台说的到小绿书、打开它
ab eval "window.__fakeShell.show('wechat', $pictures); true" >/dev/null
expect "外框说打开公众号的这一条、它其实是小绿书：到「全部小绿书」、详情开着它（防：停在公众号列表里，开不了）" \
  "$S.title() === '全部小绿书' && $N.d('.note-title')?.textContent === '周末' && !!$N.card($pictures)?.matches('[data-selected]')"
no_page_errors "小绿书"
