# 网页检查：已读和标星（browserCheck.sh 拼进来跑，接在 shellPage.sh 后面、用 browserCheck.sh 里的 open_shell 和 $S；第 1 段第 12 张工单）。
# 新原型的几条改写过来：数字跟着变（「未读」后面的未读数、侧栏来源和「全部」旁的条数、工具栏的条数；分类那部分到第 13 张，废纸篓到第 15 张）、
# 未读不打点（X 的列表；搜索结果到第 18 张）、右键没选中的那条、自动打开第一条里换筛选和「打开 0.7 秒算读过」那几条。
# 还有：行上的星星、「更多」和右键是同一份菜单、详情工具栏上的星星、U 和 S 键、换筛选从头看、筛过的列表里标掉的那条原地留着、
# 筛选空着时说什么、后台没标上时改回去。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
open_shell ""
ab eval "$(cat <<'JS'
window.__rs = (() => {
  const S = window.__shell, F = () => window.__fakeShell;
  const item = (id) => F().items.find((one) => one.id === id);
  const ids = () => S.rows().map((row) => Number(row.dataset.itemId));
  const rowOf = (id) => S.$('.item-row[data-item-id="' + id + '"]');
  const opened = () => Number(S.selected()?.dataset.itemId ?? 0);
  // 未读几条写在列表上面「未读」后面（侧栏 X 右边写的是一共几条，待定第 151 张）；没有未读不写
  const side = () => S.$$('.list-pane .segmented-option').find((b) => b.textContent.trim() === '未读')?.dataset.count ?? '';
  const unread = () => F().items.filter((one) => !one.read && !one.trashed).length;
  const seg = (label) => S.$$('.list-pane .segmented-option').find((b) => b.textContent.trim() === label);
  // 只认开着的菜单：关掉的还在淡出（慢的机器上最多留一秒）时点不着它，别点到上一个菜单里的那一项
  const menu = () => S.$$('.menu:not([data-leaving]) .menu-item .menu-name').map((one) => one.textContent);
  const pick = (label) => S.$$('.menu:not([data-leaving]) .menu-item').find((one) => one.querySelector('.menu-name')?.textContent === label)?.click();
  const right = (el) => { const r = el.getBoundingClientRect(); el.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 })); return true; };
  const starOf = (id) => rowOf(id)?.querySelector('[data-act="star"]');
  const ring = (el) => getComputedStyle(el, '::before').boxShadow;
  return { item, ids, rowOf, opened, side, unread, seg, menu, pick, right, starOf, ring };
})();
JS
)" >/dev/null
R=window.__rs
expect "外壳画出来了，自动打开了第一条" "$S.rows().length > 0 && $R.opened() === $R.ids()[0]"

# —— 打开 0.7 秒算读过（照新原型 外壳.js 的 openDetail）；未读几条写在列表上面「未读」后面
expect "自动打开的第一条，0.7 秒以后算读过（看见了就是读过）" "$R.item($R.ids()[0]).read === true"
check "标读过的是网页说的：只标打开的这一条，只改读过，不记进撤销（防：顺手把星标也改了；⌘Z 撤的是「看过一眼」）" "JSON.stringify($S.marks()) === JSON.stringify([{ ids: [$R.ids()[0]], read: true, quiet: true }])"
expect "「未读」后面写着未读几条" "$R.side() === String($R.unread())"
check "侧栏 X 那一格的悬停说明写 X 一共收了几条，不是未读几条（防：一处写未读、一处写一共，看岔；待定第 151 张）" \
  "$S.\$('.sb [data-source=\"x\"]')?.dataset.tip === 'X · ' + window.__fakeShell.items.filter((one) => one.source === 'x' && !one.trashed).length + ' 条'"
check "侧栏「全部推文」右边是一共几条，工具栏标题后面的小胶囊也是（不写「条」）" "$S.\$('.sb [data-scope=\"\"] .nav-row-count')?.textContent === String(window.__fakeShell.items.filter((one) => !one.trashed).length) && $S.\$('.list-pane .tb-count')?.textContent === String(window.__fakeShell.items.filter((one) => !one.trashed).length)"

# —— 未读不打点：条目上不打未读的蓝点，未读只看「未读」后面的数字和「未读」筛选
ab eval "window.__fakeShell.mark($R.ids().slice(1, 4), { read: false })" >/dev/null
expect "别处把第 2–4 条标成未读：「未读」后面的数字跟着变" "$R.side() === String($R.unread())"
check "未读不打点：看得见未读的条目，但上面没有强调色的小点" "(() => { const probe = document.body.appendChild(document.createElement('i')); probe.style.background = 'var(--c-accent)'; const accent = getComputedStyle(probe).backgroundColor; probe.remove(); const shown = $R.ids().slice(1, 4).filter((id) => $R.rowOf(id)).length; const dots = $S.\$\$('.item-list *').filter((el) => { const r = el.getBoundingClientRect(); return r.width > 0 && r.width <= 12 && r.height <= 12 && getComputedStyle(el).backgroundColor === accent; }).length; return shown > 0 && dots === 0; })()"

# —— 行上的星星：点了马上亮，再告诉后台；只是按钮那颗变金色，名字那一行不另带星（待定第 38 张）
second="$R.ids()[1]"
ab eval "window.__second = $second; window.__fakeShell.pause(); window.__fakeShell.mark([window.__second], { starred: false }); window.__fakeShell.resume()" >/dev/null
expect "先让第二条没标星" "$R.starOf(window.__second)?.getAttribute('aria-pressed') === 'false' && !$R.rowOf(window.__second).querySelector('.item-row-star')"
ab eval "window.__fakeShell.pause(); $R.starOf(window.__second).click()" >/dev/null
check "点行上的星星：后台还没回话，星星已经亮了（防：等后台回话才变，点了像没点）" "$R.starOf(window.__second).getAttribute('aria-pressed') === 'true' && $R.starOf(window.__second).getAttribute('aria-label') === '取消标星'"
# 变金色有一小段过渡（dur-fast），等过渡完再看颜色
expect "星星变成金色的；这一条平时只有时间前面那一颗，指到时换成按钮，不会两颗一起在（待定第 38 张，界面整理第 02 张；防：几条连着标星满屏是星）" \
  "getComputedStyle($R.starOf(window.__second)).color === (() => { const i = document.createElement('i'); i.style.color = 'var(--c-star)'; \
  document.body.append(i); const c = getComputedStyle(i).color; i.remove(); return c; })() \
  && (() => { const row = $R.rowOf(window.__second), facts = row.querySelector('.item-row-facts'); \
  return facts.querySelectorAll('.item-row-star').length === 1 \
  && (getComputedStyle(facts).visibility === 'hidden') === (getComputedStyle(row.querySelector('.item-row-acts')).opacity !== '0'); })()"
check "点星星不打开这一条（防：想标星，详情却换成了它）" "$R.opened() === $R.ids()[0]"
ab eval "window.__fakeShell.resume()" >/dev/null
expect "后台回话以后还是标着，后台那边也标上了" "$R.item(window.__second).starred === true && $R.starOf(window.__second).getAttribute('aria-pressed') === 'true'"
expect "标星的那颗是星标金；没指到的那条看不见按钮（颜色是渐变过去的，等它停下再看）" "getComputedStyle($R.starOf(window.__second)).color === $S.color('--c-star') \
  && getComputedStyle($R.rowOf($R.ids()[2]).querySelector('.item-row-acts')).opacity === '0'"

# —— 后台没标上：改回去，提示条说为什么
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
ab eval "$R.starOf(window.__second).click()" >/dev/null
expect "后台没开时点星星：改回原来的样子，提示条说「后台没开，没标上」（防：界面上取消了，其实没取消）" "$R.starOf(window.__second).getAttribute('aria-pressed') === 'true' && [...document.querySelectorAll('.toast-message')].some((t) => t.textContent === '无法连接后台，未能标记')"
ab eval "window.__fakeShell.setOnline(true)" >/dev/null
expect "后台起来了" "!document.querySelector('[role=status]') && $S.rows().length > 0"

# —— 右键没选中的那条：选中不变，菜单只管这一条，外面一圈框，菜单关掉就没了
third="$R.ids()[2]"
ab eval "window.__third = $third; window.__star0 = $R.item($R.ids()[0]).starred; window.__star3 = $R.item(window.__third).starred; $R.right($R.rowOf(window.__third))" >/dev/null
# 下载、删除已下载的那一两项照这一条下没下写（mediaFiles.sh 查），这里比菜单时先拿掉
ab eval "window.__noFiles = (names) => names.filter((name) => !/^(下载|删除|正在下载)/.test(name)); true" >/dev/null
expect "右键没选中的那条：菜单里有打开、原帖、作者页、已读、标星、放进分类、存到知识库、整理提示词、复制路径给 AI、导出、不给其他 AI 看，隔开是移到废纸篓" \
  "JSON.stringify(window.__noFiles($R.menu())) === JSON.stringify(['打开', '在浏览器打开原帖', '打开作者页', \
    $R.item(window.__third).read ? '标为未读' : '标为已读', window.__star3 ? '取消标星' : '标星', '放进分类', '存到知识库', '整理提示词', '复制路径给 AI', '导出', '不给其他 AI 看', '移到废纸篓'])"
check "右键的那条外面一圈强调色的框，不变成选中的灰块；原来选中的不变（和访达、邮件一样）" "$R.rowOf(window.__third).hasAttribute('data-context') && /\\b2px\\b/.test($R.ring($R.rowOf(window.__third))) && !$R.rowOf(window.__third).hasAttribute('data-selected') && $R.opened() === $R.ids()[0]"
ab eval "$R.right($R.rowOf(window.__third))" >/dev/null
expect "同一条再点一次右键：框还在，菜单只有一个" "$R.rowOf(window.__third).hasAttribute('data-context') && document.querySelectorAll('.menu').length === 1"
ab eval "$R.pick(window.__star3 ? '取消标星' : '标星')" >/dev/null
expect "菜单里点「标星」只标右键的那条，选中的那条不动" "$R.item(window.__third).starred !== window.__star3 && $R.item($R.ids()[0]).starred === window.__star0"
expect "菜单关了，框就没了" "!$R.rowOf(window.__third).hasAttribute('data-context') && !document.querySelector('.menu')"
ab eval "$R.right($R.rowOf(window.__third))" >/dev/null
expect "再右键" "!!document.querySelector('.menu')"
ab press Escape >/dev/null
expect "按 Esc 关菜单，框也没了" "!$R.rowOf(window.__third).hasAttribute('data-context') && !document.querySelector('.menu')"
ab eval "$R.right($S.selected())" >/dev/null
expect "右键已经选中的那条不画框（菜单管的就是选中的）" "!!document.querySelector('.menu') && !$S.selected().hasAttribute('data-context')"
ab press Escape >/dev/null

# —— 「更多」和右键是同一份菜单；「打开」打开它
ab eval "$R.rowOf(window.__third).scrollIntoView({ block: 'center' }); window.__at = null; window.__still = 0; true" >/dev/null
# 等列表滚完、量完不再挪（慢的机器上滚完那一下列表还在重新量、把这一行挪一点，菜单就开在按钮原来的地方）
expect "这一行滚到中间、停稳了" "(() => { const y = Math.round($S.box($R.rowOf(window.__third)).top); window.__still = y === window.__at ? window.__still + 1 : 0; window.__at = y; return window.__still >= 5; })()"
ab eval "$R.rowOf(window.__third).querySelector('.item-row-menu').click()" >/dev/null
expect "行上的「更多」：和右键同一份菜单，开在按钮底下" \
  "JSON.stringify(window.__noFiles($R.menu())) === JSON.stringify(['打开', '在浏览器打开原帖', '打开作者页', \
    $R.item(window.__third).read ? '标为未读' : '标为已读', $R.item(window.__third).starred ? '取消标星' : '标星', '放进分类', '存到知识库', \
    '整理提示词', '复制路径给 AI', '导出', '不给其他 AI 看', '移到废纸篓']) \
  && $S.box($S.\$('.menu')).top >= $S.box($R.rowOf(window.__third).querySelector('.item-row-menu')).bottom"
ab eval "$R.pick('打开')" >/dev/null
expect "菜单里点「打开」：详情换成这一条" "$R.opened() === window.__third && $S.\$('.detail-pane .tb-h-name')?.textContent === $R.item(window.__third).author_name"

# —— 不给其他 AI 看（知识库第 07 张）：行上看不出变化，说一声；再打开菜单写「允许」；⌘Z 改回来
ab eval "$R.right($R.rowOf(window.__third))" >/dev/null
expect "右键又开了（检查自己的准备）" "$R.menu().includes('不给其他 AI 看')"
ab eval "$R.pick('不给其他 AI 看')" >/dev/null
expect "点「不给其他 AI 看」：标上了，提示一声（防：点了没动静，不知道挡没挡住）" \
  "$R.item(window.__third).withheld === true && [...document.querySelectorAll('.toast-message')].at(-1)?.textContent === '其他 AI 将无法查阅此内容'"
ab eval "$R.right($R.rowOf(window.__third))" >/dev/null
expect "再右键：换成「允许其他 AI 看」（防：看不出这一条挡没挡）" "$R.menu().includes('允许其他 AI 看') && !$R.menu().includes('不给其他 AI 看')"
ab press Escape >/dev/null
expect "菜单关上" "$R.menu().length === 0"
ab press Meta+z >/dev/null
expect "⌘Z：又给看了" "($R.item(window.__third).withheld ?? false) === false"

# —— 详情工具栏上的星星、S 和 U 键：标选中的那条
dstar="$S.\$('.detail-pane [data-act=\"star\"]')"
ab eval "window.__s0 = $R.item(window.__third).starred; $dstar.click()" >/dev/null
expect "详情工具栏上的星星：标开着的这一条，列表那一行跟着变" "$R.item(window.__third).starred !== window.__s0 && $dstar.getAttribute('aria-pressed') === String(!window.__s0) && $R.starOf(window.__third).getAttribute('aria-pressed') === String(!window.__s0)"
ab eval "$S.hit('KeyS', 's')" >/dev/null
expect "按 S：再标回去" "$R.item(window.__third).starred === window.__s0 && $dstar.getAttribute('aria-pressed') === String(window.__s0)"
ab eval "window.__r0 = $R.item(window.__third).read; $S.hit('KeyU', 'u')" >/dev/null
expect "按 U：标为未读 / 已读" "$R.item(window.__third).read !== window.__r0"
ab eval "$S.hit('KeyU', 'u')" >/dev/null
expect "再按 U：换回来" "$R.item(window.__third).read === window.__r0"

# —— 开着的那条按 U 标成未读：一直是未读，离开它再回来才重新算读过（照「邮件」，待定第 39 张）
ab eval "window.__fakeShell.mark([window.__third], { read: true })" >/dev/null
# 「未读」后面的数是后台说变了以后再问的：等它们跟上假外框里现在的未读数，再记下按 U 之前是几（CI 的虚拟机慢，记早了记的是旧数）
unread_now="window.__fakeShell.items.filter((i) => i.source === 'x' && !i.trashed && !i.read).length"
expect "先让开着的这条是读过的，「未读」后面的数也跟上了" "$R.item(window.__third).read === true && $R.opened() === window.__third && Number($R.side()) === $unread_now"
ab eval "window.__side0 = Number($R.side()); $S.hit('KeyU', 'u')" >/dev/null
expect "按 U：开着的这条标成未读，列表右上角「未读」后面的数字加 1（用户先去那里找）" "$R.item(window.__third).read === false && Number($R.side()) === window.__side0 + 1"
sleep 2
check "过 2 秒还是未读、「未读」后面的数字还加着（防：开着停 0.7 秒又把它标回读过，按 U 像没按；待定第 39 张）" "$R.item(window.__third).read === false && Number($R.side()) === window.__side0 + 1"
ab eval "$R.rowOf($R.ids().find((id) => id !== window.__third)).click()" >/dev/null
expect "换到别的一条" "$R.opened() !== window.__third"
ab eval "$R.rowOf(window.__third).click()" >/dev/null
expect "再回到它：停 0.7 秒重新算读过" "$R.opened() === window.__third && $R.item(window.__third).read === true"
# 打开一条不到 0.7 秒就按 U：到点时不再把它标回读过（防：点开马上按 U，0.7 秒后又被自动标成读过，按 U 像没按；待定第 39 张，CI 的虚拟机慢时撞上过）
ab eval "window.__quick = $R.ids().find((id) => id !== window.__third && id !== $R.opened()); window.__fakeShell.mark([window.__quick], { read: true })" >/dev/null
expect "先让另一条是读过的" "$R.item(window.__quick).read === true && $R.rowOf(window.__quick) !== null"
ab eval "$R.rowOf(window.__quick).click()" >/dev/null
ab eval "$S.hit('KeyU', 'u')" >/dev/null
expect "点开它马上按 U：标成未读" "$R.opened() === window.__quick && $R.item(window.__quick).read === false"
sleep 1.2
check "过了 0.7 秒还是未读（打开以后自己标过的，到点不再自动标）" "$R.item(window.__quick).read === false"

# —— 「未读」后面的数字：这一页有几条未读，字还是「未读」两个字；没有未读不写
check "「未读」后面写着 X 有几条未读，数字浅灰、等宽，跟在字后面（格子的字还是「未读」）" "$R.seg('未读').dataset.count === String($R.unread()) && $R.seg('未读').textContent === '未读' && getComputedStyle($R.seg('未读'), '::after').content === '\"' + $R.unread() + '\"' && getComputedStyle($R.seg('未读'), '::after').fontVariantNumeric === 'tabular-nums'"
check "「全部」「星标」后面不写数字" "!$R.seg('全部').hasAttribute('data-count') && !$R.seg('星标').hasAttribute('data-count')"
ab eval "window.__unreadIds = window.__fakeShell.items.filter((one) => !one.read && !one.trashed).map((one) => one.id); window.__fakeShell.mark(window.__unreadIds, { read: true })" >/dev/null
expect "全都读过了：「未读」后面不写数字（不写 0）" "!$R.seg('未读').hasAttribute('data-count') && getComputedStyle($R.seg('未读'), '::after').content === 'none'"
ab eval "window.__fakeShell.mark(window.__unreadIds, { read: false })" >/dev/null
expect "又有未读了：数字回来" "$R.seg('未读').dataset.count === String(window.__unreadIds.length) && $R.side() === String(window.__unreadIds.length)"

# —— 换筛选：等于换了一张列表，从头看；详情开着的换成新列表的第一条
ab eval "$S.listScroller().scrollTop = 3000" >/dev/null
# 「未读」后面的数在切之前记下：切过去自动打开的第一条 0.7 秒后算读过，切完再记，机器忙时它可能已经读过、数字已经减了（main 上本机忙时三次撞两次）
ab eval "window.__before = Number($R.side()); $R.seg('未读').click()" >/dev/null
expect "切到「未读」：只列未读的，详情换成未读的第一条" "$R.ids().length > 0 && $R.ids().every((id) => !$R.item(id).read || id === $R.opened()) && $R.opened() === $R.ids()[0]"
check "换筛选后列表从头看" "Math.round($S.listScroller().scrollTop) === 0"
check "问后台要的是未读的那一段，时间轴也只数未读的" "$S.requests().some((p) => p === '/v1/items?source=x&limit=3000&filter=unread') && $S.countRequests().some((p) => p.includes('filter=unread'))"
expect "工具栏的条数是未读几条" "$S.\$('.list-pane .tb-count')?.textContent === String($S.rows()[0].getAttribute('aria-setsize'))"
ab eval "window.__first = $R.opened()" >/dev/null
expect "打开的那条 0.7 秒以后算读过，「未读」后面的数字减 1" "$R.item(window.__first).read === true && Number($R.side()) === window.__before - 1"
check "读过的那条在「未读」里原地留着（防：看着看着这一行突然没了，下面的整个跳上来）" "$R.ids()[0] === window.__first && !!$R.rowOf(window.__first)"
ab eval "(async () => { const [a, b] = $R.ids().filter((id) => !$R.item(id).read); window.__quick = a; const t0 = performance.now(); $R.rowOf(a).click(); await new Promise((r) => setTimeout(r, 300)); window.__gap = Math.round(performance.now() - t0); $R.rowOf(b).click(); return true; })()" >/dev/null
sleep 1
# 后台的浏览器把计时器放慢时 0.3 秒会拖成 1 秒：先看真的只停了 0.3 秒
check "只停了 0.3 秒就换走的那条，还是未读（方向键一路按下去不会全被标掉）" "window.__gap < 600 && $R.item(window.__quick).read === false"

ab eval "$R.seg('星标').click()" >/dev/null
expect "切到「星标」：只列标星的，打开星标列表的第一条" "$R.ids().length > 0 && $R.ids().every((id) => $R.item(id).starred) && $R.opened() === $R.ids()[0]"
ab eval "window.__unstar = $R.opened(); $S.hit('KeyS', 's')" >/dev/null
expect "在「星标」里取消标星：那一行原地留着，星星灭了" "$R.item(window.__unstar).starred === false && $R.starOf(window.__unstar)?.getAttribute('aria-pressed') === 'false'"
ab eval "window.__fakeShell.mark(window.__fakeShell.items.filter((one) => one.starred).map((one) => one.id), { starred: false })" >/dev/null
ab eval "$R.seg('全部').click()" >/dev/null
expect "切回「全部」：打开全部的第一条" "$R.opened() === $R.ids()[0] && $S.rows()[0]?.getAttribute('aria-setsize') === String(window.__fakeShell.items.filter((one) => !one.trashed).length)"
ab eval "$R.seg('星标').click()" >/dev/null
expect "一条标星的都没有：说「没有星标的推文」和怎么标，详情关上" "$S.\$('.list-pane .empty-state')?.textContent.includes('没有星标的推文') === true && $S.\$('.list-pane .empty-state').textContent.includes('按 S') && $S.detail() === 'none'"
check "空着时工具栏不写条数" "!$S.\$('.list-pane .tb-count')"

ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "到废纸篓：没有筛选" "$S.title() === '废纸篓' && !$S.\$('.list-pane .segmented')"
ab eval "$S.scopeRow('').click()" >/dev/null
expect "回到全部推文：还是刚才选的「星标」（每一页记着自己的筛选）" "$R.seg('星标')?.getAttribute('aria-checked') === 'true'"
ab eval "$R.seg('未读').click()" >/dev/null
expect "关着详情时切「未读」，详情保持关着" "$R.ids().length > 0 && $S.detail() === 'none'"
ab eval "$R.seg('全部').click()" >/dev/null
expect "切回「全部」" "$S.rows()[0]?.getAttribute('aria-setsize') === String(window.__fakeShell.items.filter((one) => !one.trashed).length)"
check "侧栏只列收过东西的来源：筛过的列表空着时 X 也还在（防：切到空的「星标」，侧栏的 X 不见了）" "JSON.stringify($S.sources()) === '[\"x\"]'"
no_page_errors "已读和标星"
