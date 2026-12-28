# 网页检查：复制路径给 AI（browserCheck.sh 拼进来跑，接在 multiSelect.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 17 张工单）。
# 照新原型 行为.js 的 copy：行上、详情工具栏、详情里「给 AI」那一行、菜单、多选的工具栏和那一叠、⌘C（选着字时是拷贝那段字）都复制
# 内容.md 的完整路径；几条时每条一行「- 名字（@账号）「开头」：路径」；只存了链接的没有文件、不复制；后台没开说一声。
# 剪贴板里放了什么看网页发给外框的 copy（假外框记在 sent 里）。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 3000 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__cp = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const item = (id) => F().items.find((one) => one.id === id);
  const ids = () => S.rows().map((row) => Number(row.dataset.itemId));
  const rowOf = (id) => S.$('.item-row[data-item-id="' + id + '"]');
  const copies = () => F().sent.filter((one) => one.type === 'copy').map((one) => one.text);
  const copied = () => copies().at(-1) ?? '';
  // 照假资料库的规矩，这一条的 内容.md 在哪（fakePaths.ts）：/Users/me/himind资料库/收藏/X/@账号/发布日期 开头/内容.md
  const fileOf = (id) => { const it = item(id); return '/Users/me/himind资料库/收藏/X/@' + it.author_handle + '/' + it.published_at.slice(0, 10) + ' '; };
  const isFile = (text, id) => text.startsWith(fileOf(id)) && text.endsWith('/内容.md') && !text.includes('\n');
  const toasts = () => S.$$('.toast:not([data-leaving]) .toast-message').map((one) => one.textContent);
  const last = () => toasts().at(-1) ?? '';
  const cmd = (code, key, target = window) => target.dispatchEvent(new KeyboardEvent('keydown', { code, key, metaKey: true, bubbles: true, cancelable: true }));
  const esc = () => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', bubbles: true, cancelable: true }));
  const click = (id, mods = {}) => rowOf(id).dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, ...mods }));
  const clicks = (...list) => { list.forEach(([id, mods], k) => setTimeout(() => click(id, mods), k * 120)); return true; };
  const rowActs = (id) => [...rowOf(id).querySelectorAll('.item-row-acts [data-act]')].map((one) => one.dataset.act);
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item').map((one) => [one.querySelector('.menu-name')?.textContent, one.querySelector('.menu-key, kbd')?.textContent ?? '']);
  const pick = (label) => S.$$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const rightClick = (id) => { const r = rowOf(id).getBoundingClientRect(); rowOf(id).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 })); };
  const open = () => S.$('.detail-pane .detail-body:not(.detail-ghost)');
  return { item, ids, rowOf, copies, copied, fileOf, isFile, toasts, last, cmd, esc, click, clicks, rowActs, menu, pick, rightClick, open };
})();
JS
)" >/dev/null
P=window.__cp
expect "外壳画出来了，自动打开了第一条" "$S.rows().length > 5 && !!$P.open()?.querySelector('.tweet-detail')"
ab eval "window.__c0 = $P.ids()[0]; window.__c1 = $P.ids()[1]; window.__c2 = $P.ids()[2]; true" >/dev/null

# —— 行上：鼠标指到才有的两颗加「更多」，「复制路径给 AI」在「更多」里（DESIGN.md「每条内容的常用按钮是同一组」，界面整理第 02 张）
check "行上的按钮只有标星、放进分类（和「更多」）：复制路径、打开原帖在「更多」、右键和快捷键里，界面整理第 02 张（防：一排按钮又堆回行上）" "JSON.stringify($P.rowActs(window.__c1)) === JSON.stringify(['star', 'cat'])"
ab eval "$P.rowOf(window.__c1).querySelector('.item-row-menu').click(); true" >/dev/null
expect "行上的「更多」里有「复制路径给 AI」，右边写着 ⌘C（防：收进菜单以后找不到、不知道有快捷键）" "$P.menu().some(([name, key]) => name === '复制路径给 AI' && key === '⌘C')"
ab eval "$P.pick('复制路径给 AI'); true" >/dev/null
expect "点了它：剪贴板里是这一条的 内容.md 的完整路径，只有路径（防：复制成相对路径、文件夹，或者带着标题粘不进终端）" "$P.isFile($P.copied(), window.__c1)"
expect "右下角提示条：已复制文件路径，可粘贴给 AI 读取（防：按了没反应，不知道复制上了没有）" "$P.last() === '已复制文件路径，可粘贴给 AI 读取'"
check "从行上的「更多」复制不打开那一条、不改选中（防：点按钮顺带点了那一行）" "$P.rowOf(window.__c0).hasAttribute('data-selected') && !$P.rowOf(window.__c1).hasAttribute('data-selected')"

# —— 详情：最底下那一条右边两颗，复制路径、在访达中显示
check "两颗挨着、一样大，悬停说明写清做什么（防：光有图标，不知道点了会怎样）" "(() => { const [copy, reveal] = ['copy', \
  'reveal'].map((act) => $P.open().querySelector('.info-bar [data-act=' + act + ']')); \
const a = copy.getBoundingClientRect(), b = reveal.getBoundingClientRect(); \
return copy.dataset.tip === '复制路径给 AI' && copy.dataset.tipKey === '⌘C' && reveal.dataset.tip === '在访达中显示' \
&& b.left >= a.right && Math.abs(a.top - b.top) < 1 && Math.abs(a.width - b.width) < 1; })()"
ab eval "window.__n = $P.copies().length; $P.open().querySelector('.info-bar [data-act=copy]').click(); true" >/dev/null
expect "点「复制路径给 AI」：复制开着的那条" "$P.copies().length === window.__n + 1 && $P.isFile($P.copied(), window.__c0)"

# —— 「在访达中显示」（公众号这条线第 21 张）：叫外框选中这一条的 内容.md，只给编号
ab eval "window.__r = window.__fakeShell.revealed.length; $P.open().querySelector('[data-row=ai] [data-act=reveal]').click(); true" >/dev/null
expect "点「在访达中显示」：叫外框显示开着的这一条（防：点了没反应，或者显示的是别的条）" \
  "window.__fakeShell.revealed.length === window.__r + 1 && window.__fakeShell.revealed.at(-1) === window.__c0"
check "叫外框时只给编号，不给路径（防：网页能叫外框开任意路径）" \
  "(() => { const m = window.__fakeShell.sent.filter((one) => one.type === 'reveal').at(-1); \
return m.what === 'item' && m.item === window.__c0 && !('path' in m); })()"

# —— ⌘C：没选字时复制路径；选着字时是拷贝那段字；在输入框里是拷贝打的字
ab eval "window.__n = $P.copies().length; $P.cmd('KeyC', 'c', document.body); true" >/dev/null
expect "按 ⌘C：复制选着的那条的路径（防：⌘C 只在菜单里写着，按了没用）" "$P.copies().length === window.__n + 1 && $P.isFile($P.copied(), window.__c0)"
ab eval "window.__n = $P.copies().length; getSelection().selectAllChildren($P.open().querySelector('.td-text, .tweet-detail p') ?? $P.open()); window.__allowed = $P.cmd('KeyC', 'c', document.body); true" >/dev/null
check "在详情里选着一段字按 ⌘C：不换成路径，让浏览器拷贝那段字（防：想拷一句话，剪贴板里成了路径）" "$P.copies().length === window.__n && window.__allowed === true"
ab eval "getSelection().removeAllRanges(); const box = document.createElement('input'); box.id = 'cp-box'; box.value = '打的字'; document.body.append(box); box.focus(); box.select(); window.__n = $P.copies().length; window.__allowed = $P.cmd('KeyC', 'c', box); box.remove(); true" >/dev/null
check "在输入框里按 ⌘C：拷贝打的字，不复制路径" "$P.copies().length === window.__n && window.__allowed === true"

# —— 菜单：「复制路径给 AI」⌘C，在存到知识库下面
ab eval "$P.rightClick(window.__c2); true" >/dev/null
expect "右键一条：菜单里有「复制路径给 AI」，写着 ⌘C，在「存到知识库」「整理提示词」下面" "(() => {
  const names = $P.menu().map(([name]) => name), at = names.indexOf('复制路径给 AI');
  return at > 1 && names[at - 2] === '存到知识库' && names[at - 1] === '整理提示词' && $P.menu()[at][1].includes('⌘C');
})()"
ab eval "window.__n = $P.copies().length; $P.pick('复制路径给 AI'); true" >/dev/null
expect "点它：复制右键的那条（不是开着的那条）" "$P.copies().length === window.__n + 1 && $P.isFile($P.copied(), window.__c2)"

# —— 多选：工具栏和那一叠上都有，几条每条一行
ab eval "$P.clicks([window.__c2, { metaKey: true }], [window.__c1, { metaKey: true }]); true" >/dev/null
expect "⌘ 点两条：选着三条" "$S.title() === '已选 3 条'"
check "批量工具栏：标星、放进分类、存到知识库、复制路径给 AI、移到废纸篓、更多（防：多选了复制不了，要一条条点）" \
  "JSON.stringify($S.\$\$('.list-pane .tb-right .cap-button').map((one) => one.dataset.act ?? one.getAttribute('aria-label')).slice(0, 5))
    === JSON.stringify(['star', 'cat', 'kb', 'copy', 'trash'])"
check "详情里那一叠：说能一并复制路径给 AI，最后一颗蓝的是「复制路径给 AI」（和新原型一样）" "(() => { const stack = $S.\$('.detail-pane .picked-stack'); const last = [...stack.querySelectorAll('.picked-actions button')].at(-1); return stack.querySelector('.picked-note').textContent.includes('复制路径给 AI') && last.dataset.act === 'copy' && last.dataset.variant === 'primary' && last.textContent.includes('复制路径给 AI'); })()"
ab eval "window.__n = $P.copies().length; $S.\$('.list-pane .tb-right [data-act=copy]').click(); true" >/dev/null
expect "点工具栏上的：三条一起复制，一次放进剪贴板" "$P.copies().length === window.__n + 1"
check "每条一行：「- 名字（@账号）「正文开头」：路径」，照列表的先后（防：只有路径，AI 分不清哪条是哪条；先后乱了）" "(() => { const lines = $P.copied().split('\n'); return lines.length === 3 && [window.__c0, window.__c1, window.__c2].every((id, n) => { const it = $P.item(id); return lines[n].startsWith('- ' + (it.author_name ?? it.author_handle) + '（@' + it.author_handle + '）「') && lines[n].includes('」：' + $P.fileOf(id)) && lines[n].endsWith('/内容.md'); }); })()"
expect "提示条：已复制 3 条的文件路径，可粘贴给 AI 读取" "$P.last() === '已复制 3 条的文件路径，可粘贴给 AI 读取'"
ab eval "window.__n = $P.copies().length; $S.\$('.detail-pane .picked-stack [data-act=copy]').click(); true" >/dev/null
expect "点那一叠下面的：一样三条" "$P.copies().length === window.__n + 1 && $P.copied().split('\n').length === 3"
ab eval "window.__n = $P.copies().length; $P.cmd('KeyC', 'c', document.body); true" >/dev/null
expect "多选着按 ⌘C：一样三条" "$P.copies().length === window.__n + 1 && $P.copied().split('\n').length === 3"
ab eval "$P.rightClick(window.__c1); true" >/dev/null
expect "右键选着的那几条里的一条：菜单写「复制 3 条的路径给 AI」" "$P.menu().some(([name]) => name === '复制 3 条的路径给 AI')"
ab eval "$P.esc(); true" >/dev/null
expect "菜单关了" "$P.menu().length === 0"
ab eval "$P.esc(); true" >/dev/null
expect "Esc 退出多选" "$S.title() !== '已选 3 条'"

# —— 只存了链接的：没有文件，不复制；和有文件的一起选，只复制有文件的
ab eval "window.__link = window.__fakeShell.add({ authorHandle: 'amu_tools', lead: 'https://x.com/amu_tools/status/1855', wire: { needs_completion: true } }); true" >/dev/null
expect "收进来一条只存了链接的，在最上面" "$P.ids()[0] === window.__link"
ab eval "$P.click(window.__link); true" >/dev/null
expect "选中它" "$P.rowOf(window.__link).hasAttribute('data-selected')"
ab eval "window.__n = $P.copies().length; $P.cmd('KeyC', 'c', document.body); true" >/dev/null
expect "按 ⌘C：提示条说它还没有文件，剪贴板不动（防：交给 AI 一个打不开的路径，或者说「已复制」其实没放）" "$P.last() === '此收藏尚无文件（仅保存了链接），未复制路径' && $P.copies().length === window.__n"
ab eval "$P.clicks([window.__c0, { metaKey: true }]); true" >/dev/null
expect "再 ⌘ 点一条有文件的：选着两条" "$S.title() === '已选 2 条'"
ab eval "window.__n = $P.copies().length; $P.cmd('KeyC', 'c', document.body); true" >/dev/null
expect "按 ⌘C：只复制有文件的那一条，提示条说另外一条没复制" "$P.copies().length === window.__n + 1 && $P.copied().split('\n').length === 1 && $P.copied().includes($P.fileOf(window.__c0)) && $P.last() === '已复制文件路径，另有 1 条尚无文件，未复制'"
ab eval "$P.esc(); true" >/dev/null

# —— 后台没开：说一声，剪贴板不动
ab eval "window.__fakeShell.setOnline(false); window.__n = $P.copies().length; $P.rowOf(window.__c1).querySelector('.item-row-menu').click(); true" >/dev/null
expect "（「更多」开了）" "$P.menu().length > 0"
ab eval "$P.pick('复制路径给 AI'); true" >/dev/null
expect "后台没开时点复制：提示条说后台没开，剪贴板不动（防：放进去一个旧的、别人的路径）" "$P.last() === '无法连接后台，未能复制路径' && $P.copies().length === window.__n"
ab eval "$P.click(window.__c0); true" >/dev/null
expect "后台没开时也打开有文件的那条，最底下有「在访达中显示」" "!!$P.open()?.querySelector('[data-row=ai] [data-act=reveal]')"
ab eval "window.__r = window.__fakeShell.revealed.length; $P.open().querySelector('[data-row=ai] [data-act=reveal]').click(); true" >/dev/null
expect "后台没开时点「在访达中显示」：提示条说后台没开" "$P.last() === '无法在访达中显示：无法连接后台' && window.__fakeShell.revealed.length === window.__r"
ab eval "window.__fakeShell.setOnline(true); true" >/dev/null
expect "后台又开了" "!document.querySelector('[role=status]')"
no_page_errors "复制路径"
ab set viewport 1440 900 >/dev/null
