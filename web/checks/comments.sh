# 网页检查：删评论（browserCheck.sh 拼进来跑，接在 tweetDetail.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 11 张工单）。
# 新原型 推特-详情.js 的 replies 改写过来：每条悬停出垃圾桶、⌘ 点选和「⋯」里的「选择多条删除」、选着的时候顶上「取消」「删除 N 条」、
# 「仅保留作者本人」、删的那几条先收起来、提示条说「重新抓取时会跳过」、不弹确认。还有：键盘选（Tab 到那一条按空格）、Esc 取消、
# 选着的时候点评论里的东西不打开、没删成放回来、换一条再回来删掉的不回来。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__cm = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const id = (n) => `${F().items[0].id}-r${n}`;
  const replies = () => $$('.detail-pane .reply').map((r) => r.dataset.postId);
  const row = (n) => $(`.detail-pane .reply[data-post-id="${id(n)}"]`);
  const bar = () => $$('.replies-acts button').map((b) => b.getAttribute('aria-label') ?? b.textContent);
  const button = (text) => $$('.replies-acts button').find((b) => b.textContent === text);
  const asks = () => F().sent.filter((m) => m.type === 'request' && m.path === '/v1/items/comments/delete').map((m) => JSON.parse(m.body));
  const last = () => JSON.stringify(asks().at(-1));
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  const opened = () => F().sent.filter((m) => m.type === 'open').length;
  const trash = (n) => row(n)?.querySelector('.reply-delete');
  const xy = (el) => { const r = el.getBoundingClientRect(); return `${Math.round(r.left + r.width / 2)} ${Math.round(r.top + r.height / 2)}`; };
  const metaClick = (el) => el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, metaKey: true }));
  const menu = () => $$('.menu:not([data-leaving]) .menu-item .menu-name').map((one) => one.textContent);
  const pick = (name) => $$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === name)?.click();
  const tint = (el) => getComputedStyle(el, '::before').backgroundColor;
  const soft = () => { const probe = document.createElement('i'); probe.style.color = 'var(--c-danger-soft)'; document.body.append(probe); const c = getComputedStyle(probe).color; probe.remove(); return c; };
  return { id, replies, row, bar, button, asks, last, toasts, opened, trash, xy, metaClick, menu, pick, tint, soft };
})();
JS
)" >/dev/null
M=window.__cm
item="window.__fakeShell.items[0].id"

ab eval "$S.rows()[0].click()" >/dev/null
expect "点第一条：评论区画出来，一共 6 条（作者补充两条展开，别人的 4 条收着）" "$S.\$('.detail-pane .tweet-detail')?.dataset.phase === 'ready' && $M.replies().length === 6"
check "评论区顶上：「仅保留作者本人」和「⋯」（防：要删别人的评论得一条条点）" "JSON.stringify($M.bar()) === JSON.stringify(['仅保留作者本人', '评论区的更多操作'])"
check "垃圾桶平时藏着（防：每条评论都顶着一个删除按钮，读着乱）" "getComputedStyle($M.trash(1)).opacity === '0'"
ab eval "(() => { const sc = $S.\$('.detail-pane .scroller'); sc.scrollTop = $S.\$('.replies').offsetTop - 80; return true; })()" >/dev/null
ab wait 200 >/dev/null
at=$(ab eval "$M.xy($M.row(1).querySelector('.tw-text'))" | tr -d '"'); ab mouse move ${=at} >/dev/null
expect "悬停一条评论：它的垃圾桶出来，写着「删除这条评论」，别的那条不出（防：找不到怎么删一条）" "getComputedStyle($M.trash(1)).opacity === '1' && getComputedStyle($M.trash(2)).opacity === '0' && $M.trash(1).dataset.tip === '删除这条评论'"

ab eval "$M.trash(1).click()" >/dev/null
check "点垃圾桶：不弹确认，直接让后台删这一条（防：删一条评论还要再点一次确认）" "!document.querySelector('[role=alertdialog]') && $M.last() === JSON.stringify({ id: $item, comments: [$M.id(1)] })"
expect "删好了：那条没了，提示条说「重新抓取时会跳过」，顶上改成共 5 条（防：删了不知道下次抓取会不会回来）" "!$M.row(1) && $M.toasts().includes('已删除 1 条评论，重新抓取时会跳过') && $S.\$('.replies-n').textContent === '共 5 条'"
ab mouse move 1200 880 >/dev/null

ab eval "$S.\$('.replies-toggle').click()" >/dev/null
expect "展开其他人的评论" "$S.\$\$('.replies-others .reply').length === 4 && !$S.animating()"
ab eval "window.__fakeShell.pause(); $M.trash(6).click(); true" >/dev/null
expect "后台还没回话：那一条先收起来（高度、透明度往 0 走），还在页面上（防：点了没反应，或者没删成就先没了）" "$M.row(6) && $M.row(6).getAnimations().length > 0"
ab eval "window.__asked = $M.asks().length; window.__fakeShell.setOnline(false); $M.trash(5).click(); true" >/dev/null
expect "前一条还在删，接着删另一条（这回后台没开）：照样让后台删、也收起来（防：连着删两条，第二下没反应）" "$M.asks().length === window.__asked + 1 && $M.row(5)?.getAnimations().length > 0"
ab eval "$M.metaClick($M.row(2)); true" >/dev/null
expect "还在删的时候按住 ⌘ 点一条：开始选" "$S.\$('.replies').dataset.picking === '' && $M.row(2).getAttribute('aria-checked') === 'true'"
ab eval "window.__fakeShell.resume()" >/dev/null
expect "后台回话了：删成的那一条从评论区拿掉" "!$M.row(6) && $M.replies().length === 4"
expect "后台没开的那一条：提示条说「删除失败：无法连接后台」，那一条放回来、看得清（防：界面上删了，其实还在）" "$M.toasts().includes('删除失败：无法连接后台') && $M.row(5) && $M.row(5).getAnimations().length === 0 && getComputedStyle($M.row(5)).opacity === '1' && $M.row(5).offsetHeight > 40"
check "前面那两下删完了，不把后来开始的选关掉（防：刚开始选，前一条删完把选的清掉了）" "$S.\$('.replies').dataset.picking === '' && $M.row(2).getAttribute('aria-checked') === 'true'"
ab press Escape >/dev/null
expect "Esc：不选了" "$S.\$('.replies').dataset.picking === undefined"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null

# —— ⌘ 点选：选着的时候点评论就是选，Esc 取消
ab eval "window.__asked = $M.asks().length; $M.metaClick($M.row(2))" >/dev/null
expect "按住 ⌘ 点一条：开始选，这一条选上、垫一层淡红；顶上换成「取消」「删除 1 条」，垃圾桶都收起来" "$S.\$('.replies').dataset.picking === '' && $M.row(2).getAttribute('aria-checked') === 'true' && $M.tint($M.row(2)) === $M.soft() && JSON.stringify($M.bar()) === JSON.stringify(['取消', '删除 1 条']) && !$S.\$('.reply-delete')"
check "顶上写怎么选（防：进了选的状态不知道接下来干什么）" "$S.\$('.replies-n').textContent === '点按要删除的评论'"
ab eval "$M.row(3).querySelector('.tw-text').click(); $M.row(2).querySelector('.avatar').click(); true" >/dev/null
expect "选着的时候直接点：点到的那条选上、再点一次取消，不打开里面的东西（防：想选评论却打开了原帖）" "$M.row(3).getAttribute('aria-checked') === 'true' && $M.row(2).getAttribute('aria-checked') === 'false' && $M.opened() === 0 && JSON.stringify($M.bar()) === JSON.stringify(['取消', '删除 1 条'])"
ab press Escape >/dev/null
expect "按 Esc：不选了，选上的都清掉，详情还开着（防：Esc 把整个详情关了）" "$S.\$('.replies').dataset.picking === undefined && !$S.\$('.reply[data-picked]') && $S.\$('.detail-pane .tweet-detail') && JSON.stringify($M.bar()) === JSON.stringify(['仅保留作者本人', '评论区的更多操作'])"
check "取消选的时候什么都没删" "$M.asks().length === window.__asked && $M.replies().length === 4"

# —— ⇧ 点连选（待定第 41 张）：和列表一样，从上次点的那条连到这条；再 ⇧ 点换成起点到新点之间；⌘ 点过的不丢。按眼前的先后数第几条
ab eval "window.__nth = (k) => window.__shell.\$('.detail-pane .reply[data-post-id=\"' + window.__cm.replies()[k] + '\"]'); window.__shiftClick = (el) => el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, shiftKey: true })); true" >/dev/null
checked="((...ks) => [0, 1, 2, 3].every((k) => (window.__nth(k).getAttribute('aria-checked') === 'true') === ks.includes(k)))"
ab eval "$M.metaClick(window.__nth(0)); true" >/dev/null
ab eval "window.__shiftClick(window.__nth(3)); true" >/dev/null
expect "⌘ 点第 1 条、⇧ 点第 4 条：中间的都选上，顶上写「删除 4 条」（防：要删一串评论得一条条点）" "$checked(0, 1, 2, 3) && !!$M.button('删除 4 条') && window.getSelection().isCollapsed"
ab eval "window.__shiftClick(window.__nth(1)); true" >/dev/null
expect "再 ⇧ 点第 2 条：换成起点到这一条，只剩前两条（防：⇧ 点只会加不会缩）" "$checked(0, 1) && !!$M.button('删除 2 条')"
ab eval "$M.metaClick(window.__nth(3)); true" >/dev/null
ab eval "window.__shiftClick(window.__nth(2)); true" >/dev/null
expect "⌘ 点第 4 条、再 ⇧ 点第 3 条：⌘ 点过的、前面连上的都还在（防：⌘ 和 ⇧ 混着用时丢了先选的）" "$checked(0, 1, 2, 3) && !!$M.button('删除 4 条')"
ab press Escape >/dev/null
expect "Esc 不选了，什么都没删" "$S.\$('.replies').dataset.picking === undefined && $M.asks().length === window.__asked"

# —— 「⋯」里的「选择多条删除」，用键盘选
ab eval "$S.\$('.replies-more').click()" >/dev/null
expect "「⋯」里有「选择多条删除」，写着快捷的「⌘ 点选」（防：不知道能按住 ⌘ 多选）" "JSON.stringify($M.menu()) === JSON.stringify(['选择多条删除']) && $S.\$('.menu:not([data-leaving]) .menu-key')?.textContent === '⌘ 点选'"
ab eval "$M.pick('选择多条删除')" >/dev/null
expect "点「选择多条删除」：开始选，还没选的时候「删除」点不了" "$S.\$('.replies').dataset.picking === '' && $M.button('删除')?.disabled === true"
check "选着的时候每条评论是一个勾选框，Tab 能到（防：只能用鼠标选）" "$S.\$\$('.detail-pane .reply').every((r) => r.getAttribute('role') === 'checkbox' && r.tabIndex === 0)"
ab eval "$M.row(3).focus()" >/dev/null
ab press Space >/dev/null
ab eval "$M.row(5).focus()" >/dev/null
ab press Enter >/dev/null
expect "Tab 到一条按空格、按回车：都选上，顶上写「删除 2 条」" "$M.row(3).getAttribute('aria-checked') === 'true' && $M.row(5).getAttribute('aria-checked') === 'true' && !!$M.button('删除 2 条')"
ab eval "$M.button('删除 2 条').click()" >/dev/null
check "点「删除 2 条」：一次让后台删这两条，按评论的先后（防：一条条发、删一半断了）" "$M.last() === JSON.stringify({ id: $item, comments: [$M.id(3), $M.id(5)] })"
expect "删好了：两条没了，提示条说删了 2 条，不再选（防：删完还停在选的状态）" "!$M.row(3) && !$M.row(5) && $M.toasts().includes('已删除 2 条评论，重新抓取时会跳过') && $S.\$('.replies').dataset.picking === undefined && $S.\$('.replies-n').textContent === '共 2 条'"

# —— 只留作者本人
ab eval "$M.button('仅保留作者本人').click()" >/dev/null
check "点「仅保留作者本人」：让后台删掉别人的，不一条条列（防：评论多时一次发几千个编号）" "$M.last() === JSON.stringify({ id: $item, keep: 'author' })"
expect "删好了：只剩作者补充，「其他人的评论」和「仅保留作者本人」都没了，提示条说删了其他人的几条" "JSON.stringify($M.replies()) === JSON.stringify([$M.id(2)]) && !$S.\$('.replies-toggle') && !$M.button('仅保留作者本人') && $M.toasts().includes('已删除其他人的 1 条评论，重新抓取时会跳过')"

ab eval "$S.rows()[1].click()" >/dev/null
expect "换一条" "$S.detailRequests().includes('/v1/items/detail?id=' + window.__fakeShell.items[1].id) && $S.\$('.detail-pane .tweet-detail')?.dataset.phase === 'ready'"
ab eval "$S.rows()[0].click()" >/dev/null
expect "再回来：删掉的不回来，画的是后台的（防：删掉的只在眼前藏起来，换一条再回来又出现）" "$S.\$('.detail-pane .tweet-detail')?.dataset.phase === 'ready' && JSON.stringify($M.replies()) === JSON.stringify([$M.id(2)]) && $S.\$('.replies-n').textContent === '共 1 条'"
