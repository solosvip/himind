# 网页检查：⌘K（browserCheck.sh 拼进来跑，接在 searchPanel.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 19 张工单）。
# 新原型 检查/命令面板.js 改写过来：打地方的名字（或拼音首字母）回车是去那里；对开着的这条做的事，组名写一次它的开头，每行只写做什么。
# 知识库还没露出来（「进知识库」「查看知识库条目」那几句跟着知识库的工单），只收了 X（打「小红书」那句跟着第二个来源）。
# 还有：作者、分类打拼音首字母找得到，回车去它的页；在面板里标星、放进分类和按键一样；搜到的内容回车打开它，
# 列表滚到它、它露在列表里（新原型 跳来的那条露在列表里.js）；最后一行「在全部内容中搜索」去搜索结果；
# 中文输入法选字的回车不算；Esc、点外面关掉；搜索面板和 ⌘K 一次只开一个；菜单栏的「查找或执行操作」也打开它。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__ck = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const panel = () => S.$('.command-palette');
  const input = () => S.$('.command-palette .command-input');
  const type = (text) => { const el = input(); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, text); el.dispatchEvent(new Event('input', { bubbles: true })); return true; };
  const key = (key, init = {}) => (input() ?? window).dispatchEvent(new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true, ...init }));
  const open = () => window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyK', key: 'k', metaKey: true, bubbles: true, cancelable: true }));
  const heads = () => S.$$('.command-palette .palette-h').map((one) => one.textContent);
  const rows = () => S.$$('.command-palette .palette-row .palette-t').map((one) => one.textContent);
  const keys = () => S.$$('.command-palette .palette-row').map((one) => one.querySelector('.keycap')?.textContent ?? '');
  const hi = () => S.$('.command-palette .palette-row[data-hi] .palette-t')?.textContent ?? null;
  const row = (title) => S.$$('.command-palette .palette-row').find((one) => one.querySelector('.palette-t')?.textContent === title);
  const opened = () => Number(S.selected()?.dataset.itemId ?? 0);
  const item = (id) => F().items.find((one) => one.id === id);
  const asked = () => F().sent.filter((m) => m.type === 'request' && m.path.startsWith('/v1/items?') && m.path.includes('q=')).map((m) => decodeURIComponent(m.path));
  // 露在列表里：工具栏盖着的那一截不算看得见（新原型 跳来的那条露在列表里.js 的 shown）
  const shown = (id) => { const r = S.$(`.item-row[data-item-id="${id}"]`), sc = S.listScroller(); if (!r) return false; const a = sc.getBoundingClientRect(), b = r.getBoundingClientRect(), top = a.top + parseFloat(getComputedStyle(sc).scrollPaddingTop); return b.bottom > top + 20 && b.top < a.bottom - 20; };
  return { panel, input, type, key, open, heads, rows, keys, hi, row, opened, item, asked, shown };
})();
JS
)" >/dev/null
K=window.__ck
expect "外壳画出来了，自动打开了第一条" "$S.rows().length > 0 && $K.opened() > 0 && !$S.animating()"

# —— 没打字：对开着的这条能做的事、「操作」
ab eval "$K.open()" >/dev/null
expect "按 ⌘K 弹出面板，焦点在框里（防：弹出来还得再点一下才能打字）" "!!$K.panel() && document.activeElement === $K.input() && !$S.animating()"
check "框里写着「查找作者、分类、内容，或输入要执行的操作」，右边一颗 esc 键帽" "$K.input().placeholder === '查找作者、分类、内容，或输入要执行的操作' && $S.\$('.command-palette .palette-top .keycap')?.textContent === 'esc'"
check "面板弹在窗口上方正中、和搜索面板一样宽（防：两个面板一大一小、位置不一样）" "(() => { const b = $K.panel().getBoundingClientRect(); return Math.abs(b.left + b.width / 2 - innerWidth / 2) < 1 && Math.abs(b.width - 640) < 1 && b.top > 80 && b.top < 200; })()"
check "没打字时：开着的这条的开头当组名（一行，换行写成空格）" "(() => { const lead = $K.item($K.opened()).lead.replace(/\s*\n+\s*/g, ' ').trim(); return $K.heads()[0] === lead; })()"
check "每行只写做什么、不重复这条的开头；右边写着平时按什么：标星 S、标为已读 U、放进分类 T、存到知识库 L、复制路径 ⌘C、打开原帖 O" "(() => {
  const one = $K.item($K.opened()), lead = one.lead.slice(0, 8), r = $K.rows(), k = $K.keys();
  const names = [one.starred ? '取消标星' : '标星', one.read ? '标为未读' : '标为已读', '放进分类', '存到知识库', '复制路径给 AI', '在浏览器打开原帖'];
  return r.every((t) => !t.includes(lead)) && JSON.stringify(r.slice(0, 6)) === JSON.stringify(names)
    && JSON.stringify(k.slice(0, 6)) === JSON.stringify(['S', 'U', 'T', 'L', '⌘C', 'O']);
})()"
check "下面一组「操作」：隐藏侧栏（⌥⌘S）、新建分类；第一行先挑着" "$K.heads()[1] === '操作' && $K.rows().includes('隐藏侧栏') && $K.rows().includes('新建分类') && $K.hi() === $K.rows()[0]"
check "面板开着时 ↓ 只挑下一行，不动列表（防：背后的列表跟着换了一条）" "(() => { const was = $K.opened(); $S.hit('ArrowDown'); return $K.opened() === was; })()"
ab eval "$K.key('ArrowDown')" >/dev/null
expect "框里按 ↓：挑着第二行" "$K.hi() === $K.rows()[1]"
ab eval "$K.row('新建分类').dispatchEvent(new MouseEvent('mousemove', { bubbles: true }))" >/dev/null
expect "鼠标移到一行上：挑着它" "$K.hi() === '新建分类'"

# —— 打地方的名字或拼音：第一行是那个地方，回车去那里
for pair in "设置|设置" "sz|设置" "fzl|X 的废纸篓" "废纸篓|X 的废纸篓" "标星|标星" "bx|标星"; do
  q=${pair%%|*}; want=${pair#*|}
  ab eval "$K.type('$q')" >/dev/null
  expect "打「$q」：第一行是「$want」，挑着它（防：打「设置」回车却是对开着的这条做事）" "$K.rows()[0] === '$want' && $K.hi() === '$want'"
done
ab eval "$K.type('设置')" >/dev/null
ab eval "$K.key('Enter', { isComposing: true })" >/dev/null
check "中文输入法选字时按的回车不算（防：打拼音选字一回车就跳走了）" "!!$K.panel() && !$S.\$('.settings')"
ab eval "$K.key('Enter')" >/dev/null
expect "打「设置」回车：面板关掉，到了设置" "!$K.panel() && !!$S.\$('.settings')"
ab eval "window.__fakeShell.command('back'); true" >/dev/null
expect "退回 X" "$S.title() === '全部推文' && !$S.animating()"
ab eval "$K.open()" >/dev/null
ab eval "$K.type('fzl')" >/dev/null
ab eval "$K.key('Enter')" >/dev/null
expect "打 fzl 回车：到了 X 的废纸篓" "!$K.panel() && $S.title() === '废纸篓'"
ab eval "$S.\$('[data-source=x]').click()" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文' && $S.rows().length > 0 && !$S.animating()"

# —— 作者、分类：拼音首字母找得到，回车去它的页
ab eval "$K.open()" >/dev/null
ab eval "$K.type('gjxam')" >/dev/null
expect "打 gjxam（工具箱阿木的拼音首字母）：「作者 · 1」里是工具箱阿木，写着 X、几条、@账号" "$K.heads().includes('作者 · 1') && $K.rows().includes('工具箱阿木') && $K.row('工具箱阿木').querySelector('.palette-note')?.textContent.startsWith('X · ') && $K.row('工具箱阿木').querySelector('.palette-note').textContent.endsWith('@amu_tools')"
check "作者一行左边是头像（不垫底色）" "!!$K.row('工具箱阿木').querySelector('.palette-ic[data-avatar] .avatar')"
ab eval "$K.row('工具箱阿木').click()" >/dev/null
expect "点它：面板关掉，到了工具箱阿木的作者页" "!$K.panel() && $S.\$('.profile-name')?.textContent === '工具箱阿木'"
ab eval "$K.open()" >/dev/null
ab eval "$K.type('sttsc')" >/dev/null
expect "打 sttsc（生图提示词的拼音首字母）：「分类」里是生图提示词，写着几条推文" "$K.heads().includes('分类') && $K.rows().includes('生图提示词') && /^分类 · \d+ 条推文$/.test($K.row('生图提示词').querySelector('.palette-note')?.textContent)"
ab eval "$K.row('生图提示词').click()" >/dev/null
expect "点它：到了「生图提示词」这个分类" "!$K.panel() && $S.title() === '生图提示词' && !$S.animating()"
ab eval "$S.\$('[data-source=x]').click()" >/dev/null
expect "回到全部推文" "$S.title() === '全部推文' && $S.rows().length > 0 && !$S.animating()"

# —— 对开着的这条做事：和按键是同一件事
first=$(ab eval "$K.opened()")
ab eval "$K.open()" >/dev/null
ab eval "$K.type('bx')" >/dev/null
ab eval "$K.key('Enter')" >/dev/null
expect "在面板里打 bx 回车：开着的这条标上星（和按 S 一样）" "!$K.panel() && $K.item($first).starred === true"
ab eval "$K.open()" >/dev/null
expect "再打开：写的是「取消标星」" "$K.rows()[0] === '取消标星'"
ab eval "$K.key('Enter')" >/dev/null
expect "回车：星取消了" "!$K.panel() && $K.item($first).starred === false"
ab eval "$K.open()" >/dev/null
ab eval "$K.type('fl')" >/dev/null
ab eval "$K.key('Enter')" >/dev/null
expect "打 fl 回车：弹出「放进分类」的小面板（和按 T 一样）" "!$K.panel() && !!document.querySelector('.panel[aria-label=\"放进分类\"]')"
ab press Escape >/dev/null
expect "（关掉小面板）" "!document.querySelector('.panel')"
ab eval "$K.open()" >/dev/null
ab eval "$K.type('yt')" >/dev/null
ab eval "$K.key('Enter')" >/dev/null
expect "打 yt（原帖）回车：在浏览器打开开着的这条的原帖（交给外框，和按 O 一样）" "!$K.panel() && window.__fakeShell.sent.filter((m) => m.type === 'open').at(-1)?.url === $K.item($K.opened()).url"
ab eval "$K.open()" >/dev/null
ab eval "$K.type('隐藏侧栏')" >/dev/null
ab eval "$K.key('Enter')" >/dev/null
expect "打「隐藏侧栏」回车：侧栏收起来" "!$K.panel() && document.querySelector('.win').dataset.sidebar !== 'open' && !$S.animating()"
ab eval "$K.open()" >/dev/null
expect "再打开：写的是「显示侧栏」" "$K.rows().includes('显示侧栏')"
ab eval "$K.type('显示侧栏')" >/dev/null
ab eval "$K.key('Enter')" >/dev/null
expect "回车：侧栏回来" "!$K.panel() && document.querySelector('.win').dataset.sidebar === 'open' && !$S.animating()"
ab eval "$S.toggleKey()" >/dev/null
expect "（按 ⌥⌘S 把侧栏收起来）" "document.querySelector('.win').dataset.sidebar !== 'open' && !$S.animating()"
ab eval "$K.open()" >/dev/null
ab eval "$K.type('xjfl')" >/dev/null
ab eval "$K.key('Enter')" >/dev/null
expect "侧栏收着时打 xjfl（新建分类）回车：侧栏拿出来，分类最后多一行起名字的框、已经聚焦（防：在藏着的侧栏里起名，看不见）" "!$K.panel() && !$S.animating() && document.querySelector('.win').dataset.sidebar === 'open' && document.activeElement?.placeholder === '分类名称，回车保存'"
ab press Escape >/dev/null
expect "Esc：不建了" "document.activeElement?.placeholder !== '分类名称，回车保存'"

# —— 搜到的内容：回车打开它，列表滚到它、它露在列表里（新原型 跳来的那条露在列表里.js）
ab eval "$S.listScroller().scrollTop = 0" >/dev/null
far=$(ab eval "Number($S.rows()[Math.min(24, $S.rows().length - 1)].dataset.itemId)")
expect "列表在最上面，第 25 条看不见" "!$K.shown($far)"
ab eval "$K.open()" >/dev/null
ab eval "$K.type($K.item($far).lead.slice(0, 10))" >/dev/null
expect "打它开头的十个字：「内容」里有它（问后台要的，带着打的字）" "$K.heads().includes('内容') && $K.asked().some((p) => p.includes('q=' + $K.item($far).lead.slice(0, 10).trim()))"
check "最后一行是「在全部内容中搜索「…」」" "$K.rows().at(-1) === '在全部内容中搜索「' + $K.item($far).lead.slice(0, 10).trim() + '」'"
ab eval "S=window.__shell; [...document.querySelectorAll('.command-palette .palette-row')].find((one) => one.closest('[role=group]')?.getAttribute('aria-label') === '内容').click()" >/dev/null
expect "点它：详情打开这一条" "!$K.panel() && $K.opened() === $far && !$S.animating()"
expect "列表滚到这一条，它露在列表里（防：详情换了，列表停在原地，不知道它在哪）" "$K.shown($far)"

# —— 最后一行：去搜索结果
ab eval "$K.open()" >/dev/null
ab eval "$K.type('提示词')" >/dev/null
ab eval "$K.row('在全部内容中搜索「提示词」').click()" >/dev/null
expect "点「在全部内容中搜索「提示词」」：到了搜索结果" "!$K.panel() && $S.title() === '搜索「提示词」' && $S.rows().length > 0"
ab eval "window.__fakeShell.command('back'); true" >/dev/null
expect "退回全部推文" "$S.title() === '全部推文' && !$S.animating()"

# —— 关掉、一次只开一个面板、菜单栏
ab eval "$K.open()" >/dev/null
ab eval "$K.key('Escape')" >/dev/null
expect "Esc：关掉，详情还开着（防：Esc 一路退，把详情也关了）" "!$K.panel() && $K.opened() > 0"
ab eval "$K.open()" >/dev/null
ab eval "document.querySelector('.palette-wrap').dispatchEvent(new MouseEvent('mousedown', { bubbles: true }))" >/dev/null
expect "点面板外面：关掉" "!$K.panel()"
ab eval "$K.open()" >/dev/null
ab eval "window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyF', key: 'f', metaKey: true, bubbles: true, cancelable: true }))" >/dev/null
expect "开着 ⌘K 按 ⌘F：⌘K 关掉、换成搜索面板（防：两个面板叠在一起）" "!$K.panel() && !!$S.\$('.search-panel')"
ab eval "$K.open()" >/dev/null
expect "开着搜索面板按 ⌘K：搜索面板关掉、换成 ⌘K" "!!$K.panel() && !$S.\$('.search-panel')"
ab eval "$K.key('Escape')" >/dev/null
ab eval "window.__fakeShell.command('commandPalette'); true" >/dev/null
expect "菜单栏「编辑」里点「查找或执行操作」：打开 ⌘K" "!!$K.panel() && document.activeElement === $K.input()"
ab eval "$K.key('Escape')" >/dev/null
expect "（关掉）" "!$K.panel()"

# —— 插件提示里点了「在 himind 里看」（公众号这条线第 05 张）：外框叫网页到那个来源、打开这一条，和 ⌘K 里搜到的回车一样
# 挑一条列表里还没装进来、也没开着的（往下第 80 条左右）：得到了那一页去装它、打开它
deep=$(ab eval "(() => { const xs = window.__fakeShell.items.filter((one) => one.source === 'x' && !one.trashed);
  return xs[Math.min(80, xs.length - 1)].id; })()")
check "要打开的那条没开着、还没画在列表里（检查自己的准备）" "$K.opened() !== $deep && !$S.\$('.item-row[data-item-id=\"$deep\"]')"
ab eval "window.__fakeShell.command('openSettings'); true" >/dev/null
expect "（到设置去）" "!!$S.\$('.settings') && !$S.animating()"
ab eval "window.__fakeShell.show('x', $deep); true" >/dev/null
expect "在设置里、外框说打开 X 的那一条：回到全部推文，详情开着它，它露在列表里（防：himind 拿到前面了，还停在设置；或者开的是第一条）" \
  "!$S.\$('.settings') && $S.title() === '全部推文' && $K.opened() === $deep && $K.shown($deep) && !$S.animating()"
ab eval "window.__fakeShell.show('nope', $far); true" >/dev/null
sleep 0.5
check "外框说的来源不认得：不动，还开着刚才那条（防：外面来的链接写坏了，网页跳到一个说不清的页）" "$S.title() === '全部推文' && $K.opened() === $deep"
no_page_errors "⌘K"
