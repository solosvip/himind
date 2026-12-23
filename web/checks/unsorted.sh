# 网页检查：尚未归类（browserCheck.sh 拼进来跑，接在 categories.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；待定第 31 张）。
# 侧栏「全部推文」下面的「尚未归类」和它的数，点进去只列一个分类都没进的，在里面放进分类的那一条马上离开（选中挪到下一条、提示条能撤销），
# 处理完是空状态，这一行不能改名删除、也不是拖东西进去的落点。换来源跟着换是 nav 的小测试管，⌘K 里找得到是 command-palette 的小测试管。
# 每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__un = (() => {
  const S = window.__shell, F = () => window.__fakeShell, $ = S.$, $$ = S.$$;
  const loose = () => F().items.filter((i) => i.source === 'x' && !i.trashed && !(i.categories ?? []).length).map((i) => i.id);
  const row = () => $('.sb [data-scope="尚未归类"]');
  const count = () => row()?.querySelector('.nav-row-count')?.textContent ?? '';
  const ids = () => S.rows().map((r) => Number(r.dataset.itemId));
  const opened = () => Number(S.selected()?.dataset.itemId ?? 0);
  const cats = (id) => F().items.find((i) => i.id === id)?.categories ?? [];
  const tools = () => F().categories.find((c) => c.name === 'AI 工具')?.id;
  const pickRow = (name) => $$('.panel .pick-row').find((r) => r.querySelector('.pick-name').textContent === name);
  const toasts = () => $$('.toast:not([data-leaving]) .toast-message').map((t) => t.textContent);
  const undo = (text) => { const t = $$('.toast').find((one) => one.querySelector('.toast-message')?.textContent === text); t?.querySelector('.toast-action')?.click(); return !!t; };
  const same = (a, b) => JSON.stringify([...a].sort((x, y) => x - y)) === JSON.stringify([...b].sort((x, y) => x - y));
  const cmd = (code, key) => window.dispatchEvent(new KeyboardEvent('keydown', { code, key, metaKey: true, bubbles: true, cancelable: true }));
  return { loose, row, count, ids, opened, cats, tools, pickRow, toasts, undo, same, cmd };
})();
JS
)" >/dev/null
U=window.__un
expect "外壳画出来了，侧栏有「尚未归类」" "$S.rows().length > 0 && !!$U.row()"

# —— 侧栏那一行
# 侧栏的数是另一趟请求送来的，机器慢时晚一点到（CI 上遇到过），等它到了再看
expect "「全部推文」下面、小标题「分类」上面是「尚未归类」，右边是 X 里一个分类都没进的几条（废纸篓里的不算）" "$U.row().previousElementSibling?.dataset.scope === '' && $U.row().nextElementSibling?.classList.contains('sb-sec-cat') && $U.loose().length > 2 && $U.count() === String($U.loose().length)"
check "不是一个真的分类：不在分类那几行里（没有「⋯」改名删除、不跟着拖动排序），也不是拖东西进去的落点" "!$U.row().closest('.sb-cat') && !$U.row().closest('[data-drop]') && !$U.row().closest('[data-sort]')"

# —— 点进去
ab eval "$U.row().click()" >/dev/null
expect "点进去：标题是「尚未归类」，列的正是一个分类都没进的那几条，自动打开第一条，侧栏这一行亮着" "$S.title() === '尚未归类' && $U.same($U.ids(), $U.loose()) && $U.opened() === $U.ids()[0] && $U.row().hasAttribute('aria-current')"

# —— 在里面放进分类：那一条马上离开，和移到废纸篓一样
ab eval "window.__first = $U.opened(); window.__second = $U.ids()[1]; window.__n0 = $U.loose().length; $S.hit('KeyT', 't')" >/dev/null
expect "按 T：出放进分类的小面板" "!!$U.pickRow('AI 工具')"
ab eval "$U.pickRow('AI 工具').click()" >/dev/null
expect "勾上「AI 工具」：这一条放进去了、离开列表，详情换成下一条，侧栏的数减 1（防：放进分类了还留在尚未归类里）" "$U.cats(window.__first).includes($U.tools()) && !$U.ids().includes(window.__first) && $U.opened() === window.__second && $U.count() === String(window.__n0 - 1)"
expect "提示条说放进了哪个分类，带「撤销」" "$U.toasts().some((t) => /^已将「.+」放进「AI 工具」$/.test(t))"
ab press Escape >/dev/null
expect "Esc 关掉小面板" "!$S.\$('.panel')"
ab eval "$U.undo($U.toasts().find((t) => t.endsWith('放进「AI 工具」')))" >/dev/null
expect "点「撤销」：它又不在「AI 工具」里、回到列表原来的位置，详情又打开它，侧栏的数回去" "!$U.cats(window.__first).length && $U.ids()[0] === window.__first && $U.opened() === window.__first && $U.count() === String(window.__n0)"

# —— 处理完：空状态
ab eval "$U.cmd('KeyA', 'a'); true" >/dev/null
expect "⌘A 选上全部（标题写「已选 N 条」）" "$S.rows().filter((row) => row.hasAttribute('data-selected')).length === window.__n0 && $S.title().startsWith('已选 ' + window.__n0)"
ab eval "$S.hit('KeyT', 't')" >/dev/null
expect "按 T：出小面板" "!!$U.pickRow('AI 工具')"
ab eval "$U.pickRow('AI 工具').click()" >/dev/null
expect "全都放进「AI 工具」：列表空了，说「已全部归类」，侧栏不写数字" "$U.loose().length === 0 && $S.rows().length === 0 && $S.\$('.list-pane .empty-state')?.textContent.includes('已全部归类') === true && ['', '0'].includes($U.count())"
ab press Escape >/dev/null
no_page_errors "尚未归类"
