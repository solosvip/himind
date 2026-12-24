# 网页检查：多选（browserCheck.sh 拼进来跑，接在 trash.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 16 张工单）。
# 新原型的三个检查改写过来：多选（⌘ 点、⇧ 点；退出多选时列表、详情说的是同一条）、选中托盘（列表行的灰块，点到详情里淡一档）、
# 右键没选中的那条（选中不变、一圈框、菜单只管它）。还有：⌘A 和菜单栏「全选」（输入框里是全选打的字）、批量工具栏和详情里叠起来的卡片、
# 批量标星标读放进分类移到废纸篓且一次撤销、连着选中的几行连成一整块、拖几条、在空白处框选、↑↓ 退出多选、换页清掉。每个 ✓ 后面写着它防什么问题。
# 窗口开得很高：推文一行很高，要一屏画出十来行来点（长列表只画看得见的）
ab set viewport 1440 3000 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__ms = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const item = (id) => F().items.find((one) => one.id === id);
  const ids = () => S.rows().map((row) => Number(row.dataset.itemId));
  const rowOf = (id) => S.$('.item-row[data-item-id="' + id + '"]');
  // 选着的是画出来的第几行（从 0 数）
  const picked = () => S.rows().flatMap((row, n) => (row.hasAttribute('data-selected') ? [n] : []));
  // 选着的是哪几条（编号）
  const chosen = () => S.rows().filter((row) => row.hasAttribute('data-selected')).map((row) => Number(row.dataset.itemId));
  const click = (id, mods = {}) => rowOf(id).dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, ...mods }));
  // 一下一下地点（中间等画面换好，和人点一样）：clicks([编号, 按着什么], …)
  const clicks = (...list) => { list.forEach(([id, mods], k) => setTimeout(() => click(id, mods), k * 120)); return true; };
  const cmd = (code, key, target = window) => target.dispatchEvent(new KeyboardEvent('keydown', { code, key, metaKey: true, bubbles: true, cancelable: true }));
  // Esc 按在焦点所在的地方（小面板、菜单在 document 上接它；ab press 会让后台浏览器当页面藏起来了、不再画，动效放不完）
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));
  const tools = () => S.$$('.list-pane .tb-right .cap-button').map((one) => one.dataset.act ?? one.getAttribute('aria-label'));
  const tool = (act) => S.$('.list-pane .tb-right [data-act="' + act + '"]');
  const stack = () => S.$('.detail-pane .picked-stack');
  // 详情里开着的是不是这一条（看正文开头）
  const shows = (id) => { const text = item(id).lead.split('\n')[0].trim().slice(0, 12), shown = S.$('.detail-pane .detail-body:not(.detail-ghost) .tweet-detail'); return !stack() && !!shown && shown.textContent.includes(text); };
  // 列表、详情说的是不是同一条：只有它选着，详情开着它
  const same = (id) => JSON.stringify(picked().map((n) => ids()[n])) === JSON.stringify([id]) && shows(id);
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  const last = () => toasts().at(-1) ?? '';
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item .menu-name').map((one) => one.textContent);
  const pick = (label) => S.$$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const plate = (id) => getComputedStyle(rowOf(id), '::before');
  const paint = (name) => { const probe = document.createElement('i'); probe.style.background = 'var(' + name + ')'; document.body.append(probe); const c = getComputedStyle(probe).backgroundColor; probe.remove(); return c; };
  const rightClick = (id) => { const r = rowOf(id).getBoundingClientRect(); rowOf(id).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 })); };
  const cat = (name) => F().categories.find((one) => one.name === name);
  const inCat = (id, name) => (item(id).categories ?? []).includes(cat(name)?.id);
  return { item, ids, rowOf, picked, chosen, click, clicks, cmd, esc, tools, tool, stack, shows, same, toasts, last, menu, pick, plate, paint, rightClick, cat, inCat };
})();
JS
)" >/dev/null
M=window.__ms
expect "外壳画出来了，自动打开了第一条" "$S.rows().length > 5 && $M.same($M.ids()[0])"

# —— 选中托盘：选中的一行是同一种灰块，没有投影；点到详情里淡一档，点回列表恢复
check "选中的一行垫着通栏的灰底（c-row-select），没有投影（防：选中画彩色圈、铺彩色底）" "$M.plate($M.ids()[0]).backgroundColor === $M.paint('--c-row-select') \
  && $M.plate($M.ids()[0]).boxShadow === 'none'"
ab eval "$S.\$('.detail-pane .tweet-detail').dispatchEvent(new PointerEvent('pointerdown', { bubbles: true })); true" >/dev/null
expect "点到详情里：列表选中的灰底退成浅一档（焦点不在列表）" "$M.plate($M.ids()[0]).backgroundColor === $M.paint('--c-row-select-quiet')"
# 按下就要松开：不然拖动那边一直当它还按着，后面真鼠标一挪就拖起了这一行
ab eval "$M.rowOf($M.ids()[0]).dispatchEvent(new PointerEvent('pointerdown', { bubbles: true })); window.dispatchEvent(new PointerEvent('pointerup', { bubbles: true })); true" >/dev/null
expect "点回列表：灰底恢复" "$M.plate($M.ids()[0]).backgroundColor === $M.paint('--c-row-select')"

# —— ⌘ 点、⇧ 点（和访达一样）
ab eval "window.__o = $M.ids(); $M.click(window.__o[0]); true" >/dev/null
expect "点第 1 条" "$M.same(window.__o[0])"
ab eval "$M.click(window.__o[4], { metaKey: true }); true" >/dev/null
expect "⌘ 点第 5 条：选着这两条，第 1 条也还选着" "JSON.stringify($M.picked()) === '[0,4]'"
check "选着两条：列表工具栏写「已选 2 条」，右边换成标星、放进分类、存到知识库、复制路径给 AI、移到废纸篓、更多、取消；没有「全部 / 未读 / 星标」，标题后面不写条数（防：多选了还是原来的工具栏，不知道能一起做什么）" \
  "$S.title() === '已选 2 条' && JSON.stringify($M.tools()) === JSON.stringify(['star', 'cat', 'kb', 'copy', 'trash', '更多', 'cancel'])
    && !$S.\$('.list-pane .segmented') && !$S.\$('.list-pane .tb-count')"
check "详情里换成叠起来的两张卡片，写「已选 2 条」和五个按钮（最后一颗是复制路径给 AI，第 17 张；防：详情还开着第 1 条，按 S 不知道标的是哪几条）" \
  "!!$M.stack() && $S.\$\$('.picked-card').length === 2 && $S.\$('.picked-title').textContent === '已选 2 条'
    && $S.\$\$('.picked-actions .button').map((b) => b.dataset.act).join() === 'star,cat,kb,trash,copy'
    && $S.\$('.detail-pane .tb-h').textContent === '已选 2 条'"
check "两张卡片一张比一张往下错开、小一点、斜一点，第一条压在最上面" "(() => { const [back, front] = $S.\$\$('.picked-card'); const b = getComputedStyle(back), f = getComputedStyle(front); return back.getBoundingClientRect().top > front.getBoundingClientRect().top - 1 && b.transform !== f.transform && front.textContent.includes($M.item(window.__o[0]).authorName ?? $M.item(window.__o[0]).author_name); })()"
ab eval "$M.click(window.__o[7], { shiftKey: true }); true" >/dev/null
expect "再 ⇧ 点第 8 条：从第 5 条连到第 8 条，第 1 条（⌘ 点过的）还选着" "JSON.stringify($M.picked()) === '[0,4,5,6,7]'"
check "⇧ 点不顺带选上一片字（防：连选的时候整页的字蓝成一片）" "getSelection().toString() === ''"
ab eval "$M.click(window.__o[5], { shiftKey: true }); true" >/dev/null
expect "再 ⇧ 点第 6 条：连的那一段缩成第 5–6 条，第 1 条还在（防：再 ⇧ 点时上一段没缩回去）" "JSON.stringify($M.picked()) === '[0,4,5]'"
ab eval "$M.clicks([window.__o[2], { metaKey: true }], [window.__o[3], { shiftKey: true }])" >/dev/null
expect "⌘ 点第 3 条再 ⇧ 点第 4 条：前面选着的都在，加上第 3–4 条" "JSON.stringify($M.picked()) === '[0,2,3,4,5]'"
check "连着选中的第 3–6 条连成一整块：每条的灰底都从上沿铺到下沿、直角，挨着的两条中间没有缝（防：选十行就是十颗小块叠着）" "(() => { \
  const picked = [2, 3, 4, 5].map((n) => $M.rowOf(window.__o[n])); \
  const whole = picked.every((_, n) => { const p = $M.plate(window.__o[n + 2]); return p.top === '0px' && p.bottom === '0px' && p.borderRadius === '0px'; }); \
  const joined = picked.slice(1).every((r, n) => Math.abs(r.getBoundingClientRect().top - picked[n].getBoundingClientRect().bottom) < 0.6); \
  return whole && joined; })()"
check "连着的那一块中间那条细线照样在：通栏的列表线一直在，选中不藏（界面整理第 02 张）" \
  "[2, 3, 4].every((n) => getComputedStyle($M.rowOf(window.__o[n]), '::after').backgroundImage.includes('gradient'))"
ab eval "$M.click(window.__o[1]); true" >/dev/null
expect "直接点第 2 条：从头选，只选它、打开它（工具栏回到原来的样子）" "$M.same(window.__o[1]) && $S.title() === '全部推文' && !!$S.\$('.list-pane .segmented')"
ab eval "$M.click(window.__o[3], { shiftKey: true }); true" >/dev/null
expect "再 ⇧ 点第 4 条：只连这一段（第 2–4 条）" "JSON.stringify($M.picked()) === '[1,2,3]'"

# —— 退出多选：Esc、「取消」、⌘ 点到只剩一条、↑↓；列表、详情说的始终是同一条
ab eval "$M.esc(); true" >/dev/null
expect "按 Esc：退出多选，回到开着的第 2 条（选中、详情都是它；防：跳到列表第一条，按 S 标到了看不见的那条）" "$M.same(window.__o[1]) && $S.detail() !== 'none'"
ab eval "$M.click(window.__o[3]); true" >/dev/null
expect "打开第 4 条" "$M.same(window.__o[3])"
ab eval "$M.cmd('KeyA', 'a'); true" >/dev/null
expect "⌘A：装着的全选上（画出来的每一行都选着，标题写一共几条），详情里是叠起来的卡片（最多三张）" "$M.picked().length === $M.ids().length && !!$M.stack() && $S.\$\$('.picked-card').length === 3 && $S.title() === '已选 ' + window.__fakeShell.items.filter((one) => one.source === 'x' && !one.trashed).length + ' 条'"
ab eval "$M.esc(); true" >/dev/null
expect "全选后按 Esc：回到全选前在看的第 4 条" "$M.same(window.__o[3])"
ab eval "window.__fakeShell.command('selectAll'); true" >/dev/null
expect "点菜单栏「编辑 › 全选」：和 ⌘A 一样（防：⌘A 被菜单接走以后选上的是整页的字）" "$M.picked().length === $M.ids().length && !!$M.stack()"
ab eval "$M.tool('cancel').click(); true" >/dev/null
expect "点工具栏的「取消」：和 Esc 一样回到第 4 条" "$M.same(window.__o[3])"
ab eval "$M.clicks([window.__o[1]], [window.__o[2], { metaKey: true }], [window.__o[1], { metaKey: true }])" >/dev/null
expect "⌘ 点去掉一条、只剩一条：打开留下的那条（第 3 条）" "$M.same(window.__o[2])"
ab eval "$M.clicks([window.__o[5], { metaKey: true }], [window.__o[7], { metaKey: true }])" >/dev/null
expect "⌘ 点第 6、8 条：选着三条" "JSON.stringify($M.picked()) === '[2,5,7]'"
ab eval "$S.hit('ArrowDown'); true" >/dev/null
expect "按 ↓：从上一次点的第 8 条往下走一条，退回只选第 9 条、打开它" "$M.same(window.__o[8])"

# —— 输入框里 ⌘A 是全选打的字
ab eval "const box = document.createElement('input'); box.id = 'probe'; box.value = '一段字'; document.body.append(box); box.focus(); $M.cmd('KeyA', 'a', box); true" >/dev/null
check "焦点在输入框里按 ⌘A：不选列表（防：在搜索框里全选打的字，却把整张列表选上了）" "$M.picked().length === 1"
ab eval "document.getElementById('probe').remove()" >/dev/null

# —— 批量标星、标读：一次做、一次撤销
ab eval "$M.clicks([window.__o[1]], [window.__o[3], { shiftKey: true }]); window.__b = [window.__o[1], window.__o[2], window.__o[3]]; window.__s0 = window.__b.map((id) => $M.item(id).starred); window.__s = !window.__s0.every(Boolean); true" >/dev/null
expect "选着第 2–4 条" "JSON.stringify($M.picked()) === '[1,2,3]'"
ab eval "window.__asked = window.__fakeShell.sent.filter((m) => m.path === '/v1/items/mark').length; $S.hit('KeyS', 's'); true" >/dev/null
expect "按 S：三条一起标星（有一条没标就是都标上），后台只问了一回（防：只标了详情开着的那条；一条一问，撤销要撤三下）" "window.__b.every((id) => $M.item(id).starred === window.__s) && window.__fakeShell.sent.filter((m) => m.path === '/v1/items/mark').length === window.__asked + 1"
expect "批量工具栏的星星跟着变：都标了是亮的、写「取消标星」" "$M.tool('star').getAttribute('aria-pressed') === String(window.__s) && $M.tool('star').dataset.tip === (window.__s ? '取消标星' : '标星')"
ab eval "$M.cmd('KeyZ', 'z'); true" >/dev/null
expect "⌘Z：三条一起撤回原来的样子，提示条说撤的是「标星 3 条」（防：一次撤销只撤回一条）" "window.__b.every((id, k) => $M.item(id).starred === window.__s0[k]) && $M.last() === '已撤销：' + (window.__s ? '标星' : '取消标星') + ' 3 条'"
ab eval "window.__r = window.__b.every((id) => $M.item(id).read); $S.hit('KeyU', 'u'); true" >/dev/null
expect "按 U：三条一起标成已读 / 未读" "window.__b.every((id) => $M.item(id).read === !window.__r)"
check "还选着那三条" "JSON.stringify($M.picked()) === '[1,2,3]'"

# —— 放进分类：小面板贴着批量工具栏上的标签按钮，说对几条生效；一次撤销
ab eval "$S.hit('KeyT', 't'); true" >/dev/null
expect "按 T：小面板贴着工具栏上的标签按钮开，底下写「对选中的 3 条生效」" "!!$S.\$('.panel') && Math.abs($S.\$('.panel').getBoundingClientRect().top - $M.tool('cat').getBoundingClientRect().bottom) < 24 && $S.\$('.panel .pick-foot').textContent.includes('对选中的 3 条生效')"
ab eval "window.__c = window.__fakeShell.categories.find((one) => !window.__b.some((id) => ($M.item(id).categories ?? []).includes(one.id))).name; $S.\$\$('.panel .pick-row').find((r) => r.querySelector('.pick-name').textContent === window.__c).click(); true" >/dev/null
expect "勾一个分类：三条都放进去了" "window.__b.every((id) => $M.inCat(id, window.__c))"
ab eval "$M.esc(); true" >/dev/null
expect "Esc 关小面板（还选着三条）" "!$S.\$('.panel') && $M.picked().length === 3"
ab eval "$M.cmd('KeyZ', 'z'); true" >/dev/null
expect "⌘Z：三条一起从这个分类里拿出来" "window.__b.every((id) => !$M.inCat(id, window.__c)) && $M.last() === '已撤销：放进分类 3 条'"

# —— 右键：选着的那几条里的一条，菜单对几条；没选着的那条只对它，一圈框，选中不变
ab eval "$M.rightClick(window.__o[2]); true" >/dev/null
expect "右键选着的那几条里的一条：菜单对 3 条（没有「打开」，写「将 3 条移到废纸篓」）" "$M.menu().includes('将 3 条移到废纸篓') && !$M.menu().includes('打开')"
ab eval "$M.esc(); true" >/dev/null
expect "Esc 关菜单" "$M.menu().length === 0 && $M.picked().length === 3"
ab eval "window.__x = window.__o[6]; window.__xs = $M.item(window.__x).starred; $M.rightClick(window.__x); true" >/dev/null
expect "右键没选着的第 7 条：选着的还是那三条，它外面一圈强调色的框、不变成选中（防：右键以后原来选着的都丢了）" "JSON.stringify($M.picked()) === '[1,2,3]' && $M.rowOf(window.__x).hasAttribute('data-context') && $M.plate(window.__x).boxShadow === $S.shadow('--sh-context')"
check "菜单只对它一条（有「打开」，没有「3 条」）" "$M.menu().includes('打开') && $M.menu().includes('移到废纸篓')"
ab eval "$M.rightClick(window.__x); true" >/dev/null
expect "同一条再点一次右键：框还在，菜单只有一个" "$M.rowOf(window.__x).hasAttribute('data-context') && $S.\$\$('.menu:not([data-leaving])').length === 1"
ab eval "$M.pick(window.__xs ? '取消标星' : '标星'); true" >/dev/null
expect "菜单里点「标星」：只标右键的那条，选着的三条不动；菜单关了框就没了" "$M.item(window.__x).starred === !window.__xs && window.__b.every((id, k) => $M.item(id).starred === window.__s0[k]) && !$M.rowOf(window.__x).hasAttribute('data-context')"
ab eval "$M.rightClick(window.__x); true" >/dev/null
expect "再右键它" "$M.rowOf(window.__x).hasAttribute('data-context')"
ab eval "$M.esc(); true" >/dev/null
expect "按 Esc 关菜单：框也没了，还选着那三条（Esc 先关菜单，不退出多选）" "!$M.rowOf(window.__x).hasAttribute('data-context') && $M.menu().length === 0 && $M.picked().length === 3"

# —— 行上的按钮：点的是选着的那几条里的一条，对那几条
ab eval "$M.rowOf(window.__o[3]).querySelector('[data-act=star]').click(); true" >/dev/null
expect "点选着的一行上的星星：三条一起标星" "window.__b.every((id) => $M.item(id).starred === window.__s)"
ab eval "$M.cmd('KeyZ', 'z'); true" >/dev/null
expect "⌘Z 撤回去" "window.__b.every((id, k) => $M.item(id).starred === window.__s0[k])"

# —— 拖几条：卡片叠成一叠、写着几条；落到分类上三条都进去
ab eval "window.__c2 = window.__fakeShell.categories.find((one) => !window.__b.some((id) => ($M.item(id).categories ?? []).includes(one.id))).name; true" >/dev/null
xy() { local p=$(ab eval "(() => { const r = $1.getBoundingClientRect(); return Math.round(r.left + r.width / 2) + ' ' + Math.round(r.top + r.height / 2); })()"); print -r -- ${p//\"/}; }
from=$(xy "$M.rowOf(window.__o[2]).querySelector('.item-row-avatar')"); to=$(xy "$S.\$('.sb [data-drop=\"cat:' + $M.cat(window.__c2).id + '\"]')")
x=${from% *} y=${from#* } tx=${to% *} ty=${to#* }
ab mouse move $x $y >/dev/null; ab mouse down >/dev/null
for k in 1 2 3 4 5 6 7 8 9 10; do ab mouse move $(( x + (tx - x) * k / 10 )) $(( y + (ty - y) * k / 10 )) >/dev/null; done
sleep 0.3
to=$(xy "$S.\$('.sb [data-drop=\"cat:' + $M.cat(window.__c2).id + '\"]')"); ab mouse move ${=to} >/dev/null
expect "按住选着的一条拖起来：一叠三张卡片，落点上写着放进哪个分类（防：多选着只拖得动按住的那一条）" "document.querySelectorAll('.drag-card').length === 3 && document.querySelector('.drag-label')?.textContent === '放进「' + window.__c2 + '」'"
ab mouse up >/dev/null
expect "松手：三条都放进去了，提示条说「已将 3 条放进「…」」" "window.__b.every((id) => $M.inCat(id, window.__c2)) && $M.last() === '已将 3 条放进「' + window.__c2 + '」'"
ab eval "$M.cmd('KeyZ', 'z'); true" >/dev/null
expect "⌘Z 撤回去" "window.__b.every((id) => !$M.inCat(id, window.__c2))"

# —— 批量移到废纸篓：一次撤销整批回来
ab eval "window.__binned = window.__fakeShell.items.filter((one) => one.trashed).length; $M.cmd('Backspace', 'Backspace'); true" >/dev/null
expect "按 ⌘⌫：三条都进了废纸篓，列表里没了，退出多选；提示条「已将 3 条移到废纸篓」带撤销" "window.__b.every((id) => $M.item(id).trashed && !$M.rowOf(id)) && $M.last() === '已将 3 条移到废纸篓' && $M.picked().length <= 1 && $S.title() === '全部推文'"
ab eval "$M.cmd('KeyZ', 'z'); true" >/dev/null
# 没过时印出每条在不在废纸篓、在不在列表、废纸篓里几条、提示条说的什么（待定第 18 张：机器很忙时偶发没过，本机复现不出）；
# 还有原来最上面几条的顺序（order）、列表画出来的最上面几行（shown）、选着哪一行（selected）：长列表画的是连着的一段，
# 少的那条前后两条都画着、它没有，就是撤销以后列表的数据里漏了它，不是没画到（待定第 153 张：12-15 碰到两回）
expect "⌘Z：三条一起回来（防：一次撤销只回来一条）" "(window.__b.every((id) => !$M.item(id).trashed && !!$M.rowOf(id)) \
&& window.__fakeShell.items.filter((one) => one.trashed).length === window.__binned) || JSON.stringify({ trashed: window.__b.map((id) => $M.item(id).trashed), \
rows: window.__b.map((id) => !!$M.rowOf(id)), binned: window.__fakeShell.items.filter((one) => one.trashed).length, was: window.__binned, toast: $M.last(), \
title: $S.title(), order: window.__o.slice(0, 6), shown: $S.\$\$('.list-pane .item-row').slice(0, 6).map((row) => Number(row.dataset.itemId)), \
selected: Number($S.\$('.list-pane .item-row[data-selected]')?.dataset.itemId ?? 0) })"

# —— 详情里那一叠上的按钮
ab eval "$S.\$('.list-pane .scroller').scrollTop = 0; true" >/dev/null
expect "滚回列表最上面" "!!$M.rowOf(window.__o[0]) && !!$M.rowOf(window.__o[1])"
ab eval "$M.clicks([window.__o[0]], [window.__o[1], { metaKey: true }])" >/dev/null
expect "⌘ 点两条" "JSON.stringify($M.chosen()) === JSON.stringify([window.__o[0], window.__o[1]]) && !!$M.stack()"
ab eval "window.__p = [window.__o[0], window.__o[1]]; window.__p0 = window.__p.map((id) => $M.item(id).starred); window.__ps = !window.__p0.every(Boolean); $S.\$('.picked-actions [data-act=star]').click(); true" >/dev/null
expect "点那一叠下面的「标星」：两条一起标，按钮跟着换（都标了写「取消标星」）" "window.__p.every((id) => $M.item(id).starred === window.__ps) && $S.\$('.picked-actions [data-act=star]').textContent === (window.__ps ? '取消标星' : '标星')"
ab eval "$M.cmd('KeyZ', 'z'); true" >/dev/null
expect "⌘Z 撤回去" "window.__p.every((id, k) => $M.item(id).starred === window.__p0[k])"

# —— 换页清掉
ab eval "$S.\$('.sb [data-scope=\"废纸篓\"]').click(); true" >/dev/null
expect "多选着点侧栏的废纸篓：选中清掉，标题是「废纸篓」" "$S.title() === '废纸篓' && $M.picked().length <= 1 && !$M.stack()"
# —— 废纸篓里多选：放回、彻底删除
ab eval "window.__t0 = window.__fakeShell.items.filter((one) => one.trashed && one.source === 'x').map((one) => one.id); true" >/dev/null
ab eval "$S.\$('.sb [data-scope=\"\"]').click(); true" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文' && $S.rows().length > 3 && !$S.animating()"
ab eval "window.__w = $M.ids().slice(0, 2); $M.clicks([window.__w[0]], [window.__w[1], { metaKey: true }])" >/dev/null
expect "⌘ 点两条" "$M.picked().length === 2"
ab eval "$M.cmd('Backspace', 'Backspace'); true" >/dev/null
expect "扔两条进废纸篓" "window.__w.every((id) => $M.item(id).trashed)"
ab eval "$S.\$('.sb [data-scope=\"废纸篓\"]').click(); true" >/dev/null
expect "到废纸篓" "$S.title() === '废纸篓' && window.__w.every((id) => !!$M.rowOf(id))"
ab eval "$M.clicks([window.__w[0]], [window.__w[1], { metaKey: true }])" >/dev/null
expect "废纸篓里 ⌘ 点两条：工具栏是放回、彻底删除、更多、取消；那一叠下面是放回、彻底删除" "JSON.stringify($M.tools()) === JSON.stringify(['restore', 'purge', '更多', 'cancel']) && $S.\$\$('.picked-actions .button').map((b) => b.dataset.act).join() === 'restore,purge' && $S.\$('.picked-note').textContent === '可一并放回或彻底删除'"
ab eval "$M.tool('restore').click(); true" >/dev/null
expect "点「放回」：两条一起回去了" "window.__w.every((id) => !$M.item(id).trashed && !$M.rowOf(id)) && $M.last() === '已将 2 条从废纸篓放回'"

# —— 框选：在列表空白处按下拖
ab eval "$S.\$('.sb [data-scope=\"\"]').click(); true" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文' && !$S.animating()"
ab eval "$S.\$('.list-pane .scroller').scrollTop = 1e6; true" >/dev/null
# 滚到底以后要等长列表把底下那几行画出来再取「最后一行」：滚动的那一下画着的还是上面那段，取到的最后一行在窗口上面老远，
# 算出来的点落在窗口外面（2026-11-26 CI 上偶发 elementFromPoint 拿到 null，待定第 21 张；本机在同一下里取，最后一行下沿 -1491）
# 也防长列表跳到底时少滚一截（界面整理第 02 张：换上新行的那一瞬页面变矮，浏览器把位置往回夹了 34，没还回去）
expect "滚到列表最底下，底下那几行画出来了" "(() => { const s = $S.\$('.list-pane .scroller'), p = s.getBoundingClientRect(), last = $S.rows().at(-1)?.getBoundingClientRect(); return s.scrollTop + s.clientHeight >= s.scrollHeight - 2 && !!last && last.bottom > p.top && last.bottom <= p.bottom && !$S.animating(); })()"
spot=$(ab eval "(() => { const rows = $S.rows(), last = rows.at(-1).getBoundingClientRect(), pane = $S.\$('.list-pane .scroller').getBoundingClientRect(); return Math.round(pane.left + pane.width / 2) + ' ' + Math.round(Math.min(pane.bottom - 6, last.bottom + 20)) + ' ' + Math.round(rows.at(-2).getBoundingClientRect().top + 10); })()"); spot=${spot//\"/}
parts=(${=spot})
empty=$(ab eval "(() => { const el = document.elementFromPoint(${parts[1]}, ${parts[2]}); return !el.closest('.list-row') && !!el.closest('.list-pane'); })()")
if [[ $empty == true ]]; then
  ab mouse move ${parts[1]} ${parts[2]} >/dev/null; ab mouse down >/dev/null
  for k in 1 2 3 4 5; do ab mouse move $(( ${parts[1]} - 40 )) $(( ${parts[2]} + (${parts[3]} - ${parts[2]}) * k / 5 )) >/dev/null; done
  expect "从最后一条下面的空白处往上拖：画出框选框，框到的最后两条选上" "!!document.querySelector('.marquee') && JSON.stringify($M.picked()) === JSON.stringify([$S.rows().length - 2, $S.rows().length - 1])"
  ab mouse up >/dev/null
  expect "松手：框没了，还选着那两条" "!document.querySelector('.marquee') && $M.picked().length === 2 && $S.title() === '已选 2 条'"
  ab eval "$M.esc(); true" >/dev/null
  expect "Esc 退出多选" "$M.picked().length <= 1"
else
  check "最后一条下面有空白能拖框（防：列表下面没留空白，框选没处下手）" "false"
fi
no_page_errors "多选"
ab set viewport 1440 900 >/dev/null
