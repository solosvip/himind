# 网页检查的设计规范页（browserCheck.sh 拼进来跑，自己开页，第 1 段第 07 张工单）：
# 菜单、右键菜单、下拉选择、悬停说明，用真鼠标、真键盘走一遍。每个 ✓ 后面写着它防什么问题。
# 菜单开着时，打开它的按钮跟着页面滚走了它就关：菜单开着时挪鼠标用 mouse_at（不滚页面），mouse_to 只在菜单关着时用。

open_design_page  # 开页、鼠标的几个动作在 lib/designPage.zsh
more="$P.part('menu-button')"
menu0="$P.menus()[0]"
menu1="$P.menus()[1]"


if section 1 菜单用键盘; then
check "设计规范页有「菜单和悬停说明」这一节" "!!document.getElementById('ds-float')"

# —— 「更多」菜单：点开在按钮下方，键盘走得动
mouse_to "$more"; click; sleep 0.3
check "点「更多」：开出一个菜单，贴在按钮下方、左边对齐，焦点进了菜单，按钮写明菜单开着" "$P.menus().length === 1 && Math.abs($P.box($menu0).left - $P.box($more).left) < 0.5 && $P.box($menu0).top > $P.box($more).bottom && $menu0.contains(document.activeElement) && $more.getAttribute('aria-expanded') === 'true'"
check "菜单出现的动法是控件那一档：0.24 秒、带一点回弹（DESIGN.md「动效」）" "Math.abs(parseFloat(getComputedStyle($menu0).animationDuration) * 1000 - $P.px('--t-control')) < 1 && getComputedStyle($menu0).animationTimingFunction === (() => { const probe = document.createElement('div'); probe.style.animationTimingFunction = 'var(--ease-control)'; document.body.append(probe); const v = getComputedStyle(probe).animationTimingFunction; probe.remove(); return v; })()"
check "菜单是浅玻璃：后面糊掉，带浮层的影子" "getComputedStyle($menu0).backdropFilter !== 'none' && getComputedStyle($menu0).boxShadow === $P.shadow('--sh-float')"
ab press ArrowDown >/dev/null
check "按 ↓：停在第一项，小标题跳过" "$P.lit() === '标为已读'"
ab press ArrowDown >/dev/null; ab press ArrowDown >/dev/null
check "再按两下 ↓：灰掉的「放进分类」跳过，停在「排序方式」" "$P.lit() === '排序方式'"
ab press ArrowDown >/dev/null; ab press ArrowDown >/dev/null
check "再按两下 ↓：分隔线跳过，停在「移到废纸篓」" "$P.lit() === '移到废纸篓'"
ab press ArrowDown >/dev/null
check "最后一项再按 ↓：回到第一项" "$P.lit() === '标为已读'"
ab press End >/dev/null
check "End 到最后一项" "$P.lit() === '移到废纸篓'"
ab press Home >/dev/null
check "Home 回第一项" "$P.lit() === '标为已读'"
ab press "复" >/dev/null
check "打「复」：跳到「复制路径给 AI」" "$P.lit() === '复制路径给 AI'"
sleep 0.9 # 隔开一会儿，算新打的字
ab press "标" >/dev/null
check "打「标」：从下一项找起，绕回到「标为已读」" "$P.lit() === '标为已读'"
sleep 0.9
ab press "标" >/dev/null
check "再打「标」：到下一个「标」开头的「标星」" "$P.lit() === '标星'"
ab press ArrowDown >/dev/null; ab press ArrowRight >/dev/null
check "在「排序方式」上按 →：开出下一级，停在它第一项，键盘归下一级" "$P.menus().length === 2 && $P.lit(1) === '按添加时间' && $menu1.contains(document.activeElement) && $P.menuItem('排序方式').getAttribute('aria-expanded') === 'true'"
check "下一级贴在这一项右边，第一项和它对齐；现在选的那一项打着勾" "Math.abs($P.box($P.menuItem('按添加时间', 1)).top - $P.box($P.menuItem('排序方式')).top) < 1 && $P.box($menu1).left > $P.box($menu0).left + $P.box($menu0).width / 2 && $P.menuItem('按添加时间', 1).getAttribute('aria-checked') === 'true'"
# 淡出只有 0.12 秒，等检查去看时早没了：加进页面的那一刻就记下来
ab eval "window.__ghosts = []; new MutationObserver((list) => list.forEach((m) => m.addedNodes.forEach((n) => n.matches?.('.menu[data-leaving]') && window.__ghosts.push(n)))).observe(document.body, { childList: true }); 1" >/dev/null
ab press ArrowDown >/dev/null; ab press ArrowLeft >/dev/null
check "按 ←：下一级收回，回到「排序方式」上，键盘归回上一级" "$P.menus().length === 1 && $P.lit() === '排序方式' && document.activeElement === $menu0"
check "收回的下一级淡出（不是一下就没了），淡出的那份不能点、读屏不念、不和真的撞编号" "(() => { const ghost = window.__ghosts[0]; return window.__ghosts.length === 1 && ghost.getAttribute('aria-hidden') === 'true' && !ghost.hasAttribute('role') && !ghost.querySelector('[id]') && ghost.textContent.includes('按添加时间'); })()"
ab wait --fn "!window.__ghosts[0].isConnected" >/dev/null 2>&1 || true
check "淡出画完就拿掉" "!window.__ghosts[0].isConnected && document.querySelectorAll('.menu').length === 1"
ab press ArrowUp >/dev/null; ab press Enter >/dev/null
expect "按 ↩：执行「标星」，菜单关掉，焦点还给「更多」" "$P.part('menu-result').textContent === '选了：标星' && $P.menus().length === 0 && document.activeElement === $more && $more.getAttribute('aria-expanded') === 'false'"
menus_gone
check "关掉的菜单淡出后从页面上拿掉" "document.querySelectorAll('.menu').length === 0"

# —— 外面滚动了：按钮没挪的不收，跟着滚走的才收
ab eval "(() => { const box = document.createElement('div'); box.id = 'ds-aside';
  box.style.cssText = 'position: fixed; left: 0; bottom: 0; width: 40px; height: 40px; overflow: auto';
  box.innerHTML = '<div style=\"height: 400px\"></div>'; document.body.append(box); $more.click(); return true; })()" >/dev/null
expect "点「更多」：菜单又开了" "$P.menus().length === 1"
ab eval "window.__scrolled = 0; document.addEventListener('scroll', () => window.__scrolled++, true);
  document.getElementById('ds-aside').scrollTop = 200; window.dispatchEvent(new Event('resize')); true" >/dev/null
expect "旁边那一栏滚了" "window.__scrolled > 0"
check "别处滚了一下、窗口报了一声改大小其实没变：菜单还开着（防：换了一条马上点「更多」，菜单一闪就没）" "$P.menus().length === 1"
ab eval "document.getElementById('ds-aside').remove(); window.scrollBy({ top: 60, behavior: 'instant' }); true" >/dev/null
expect "页面滚了，按钮跟着挪走：菜单收起（防：菜单停在半空，不知道是谁的）" "$P.menus().length === 0"
menus_gone

no_page_errors "零件：菜单用键盘"
fi

if section 2 菜单用鼠标; then
# —— 鼠标：停一会儿开下一级，斜着往下一级走不关
mouse_to "$more"; click; sleep 0.3
ab eval "window.__said = $P.part('menu-result').textContent" >/dev/null
mouse_at "$P.menuItem('放进分类')"
check "鼠标停在灰掉的项上：不高亮" "$P.lit() === null"
click
check "点灰掉的「放进分类」：没反应，菜单还开着" "$P.menus().length === 1 && $P.part('menu-result').textContent === window.__said"
mouse_at "$P.menuItem('排序方式')"; sleep 0.4
check "鼠标停在「排序方式」上：一会儿开出下一级（不用点）" "$P.menus().length === 2 && $P.lit() === '排序方式' && $P.menuItem('排序方式').hasAttribute('data-open')"
# 往下一级斜着走：先落到下面一项的右头，马上进下一级（两步中间不停：停够宽限就算换了，宽限是 Menu.tsx 的 GRACE_MS）。
# 两步用 agent-browser 的 batch 一回发出去：原来是两回 agent-browser，机器忙时光起第二回就过了宽限、真的换过去了
# （2026-12-02 本机挤时撞上过；第 132 张：CI 里三回各隔 787、681、733 毫秒）。页面里照旧记下两步各是几时到的，
# 隔得超过宽限的这一回不算数，回到「排序方式」等下一级开出来再走，最多三回；隔得够近还换过去了，才是真没过
grace=300
via=$(point "$P.menuItem('复制路径给 AI'), 0.95")
to=$(point "$P.menuItem('按作者', 1)")
ab eval "window.__steps = []; if (!window.__stepsWatched) { window.__stepsWatched = true; document.addEventListener('pointermove', (e) => window.__steps.push([performance.now(), e.clientX, e.clientY]), true); } true" >/dev/null
for _ in 1 2 3; do
  ab eval "window.__steps.length = 0" >/dev/null
  ab batch --bail "mouse move $via" "mouse move $to" >/dev/null
  # 两步隔了几毫秒：到「按作者」那一下减去到「复制路径给 AI」那一下。页面没收到路过的那一下（浏览器把一帧里的几下挪动并成了一下）
  # 记 -1、这回不算：只收到「按作者」，就成了直接跳进下一级，没走过「复制路径给 AI」，过了也说明不了什么
  gap=$(ab eval "(() => {
    const s = window.__steps;
    const at = (p) => { const [x, y] = p.split(' ').map(Number); return s.find((e) => Math.abs(e[1] - x) < 1 && Math.abs(e[2] - y) < 1); };
    const a = at('$via'), b = at('$to');
    return a && b ? Math.round(b[0] - a[0]) : -1;
  })()")
  sleep 0.4
  (( gap >= 0 && gap < grace )) && break
  (( gap < 0 )) && print -r -- "  （两步并成了一下，页面没收到路过「复制路径给 AI」那一下，这回不算，回「排序方式」重走）"
  (( gap >= grace )) && print -r -- "  （两步隔了 $gap 毫秒，过了宽限，机器太忙这回不算，回「排序方式」重走）"
  mouse_at "$P.menuItem('排序方式')"
  ab wait --fn "$P.menus().length === 2 && $P.lit() === '排序方式'" >/dev/null 2>&1 || true
done
(( gap >= 0 && gap < grace )) || print -r -- "  （三回都没走成，下面核对的是真换过去以后的样子：这一条没过多半是机器太忙，不是菜单坏了）"
check "往下一级斜着走、路过「复制路径给 AI」：下一级不关，停在「按作者」上" "$P.menus().length === 2 && $P.lit(1) === '按作者' && $P.lit() === '排序方式'"
click
expect "点下一级里的「按作者」：菜单关掉" "$P.menus().length === 0"
menus_gone
mouse_to "$more"; click; sleep 0.3
check "再打开：「排序方式」那一行右边的小胶囊里写着现在选的「按作者」，不换行（防：写到第二行，菜单忽高忽矮）" "(() => { const item = $P.menuItem('排序方式'), value = item.querySelector('.menu-value[data-pill]'), name = item.querySelector('.menu-name'); const a = value.getBoundingClientRect(), b = name.getBoundingClientRect(); return value.textContent === '按作者' && a.left > b.right && Math.abs(a.top + a.height / 2 - b.top - b.height / 2) <= 1; })()"
mouse_at "$P.menuItem('排序方式')"; sleep 0.4
check "下一级里打勾的换成了「按作者」" "$P.menuItem('按作者', 1).getAttribute('aria-checked') === 'true' && $P.menuItem('按添加时间', 1).getAttribute('aria-checked') === 'false'"
via=$(point "$P.menuItem('复制路径给 AI'), 0.95")
ab mouse move ${=via} >/dev/null; sleep 0.6
check "斜着走到一半停在「复制路径给 AI」上不动：过一会儿换过去，下一级关掉" "$P.menus().length === 1 && $P.lit() === '复制路径给 AI'"
mouse_at "$P.menuItem('排序方式')"; sleep 0.4
ab press Escape >/dev/null
check "鼠标开出的下一级还开着时按 Esc：先收下一级，菜单还在" "$P.menus().length === 1"
ab press Escape >/dev/null
expect "再按 Esc：菜单关掉，焦点还给「更多」" "$P.menus().length === 0 && document.activeElement === $more"

no_page_errors "零件：菜单用鼠标"
fi

if section 3 菜单怎么关、靠边、右键、下拉选择; then
# —— 怎么关：点外面、再点一下按钮；同一时间只开一个
menus_gone
mouse_to "$more"; click; sleep 0.3
mouse_away; click
check "点菜单外面：菜单关掉" "$P.menus().length === 0"
menus_gone
mouse_to "$more"; click; sleep 0.3; click
check "再点一下「更多」：收起" "$P.menus().length === 0 && $more.getAttribute('aria-expanded') === 'false'"
menus_gone
mouse_to "$more"; click; sleep 0.3
mouse_at "$P.part('context-area'), 0.5"; right_click; sleep 0.3
check "开着「更多」时在别处点右键：旧的关掉，只剩一个，从鼠标那一点往右下展开" "$P.menus().length === 1 && $P.menus()[0].querySelector('.menu-item') && Math.abs($P.box($menu0).left - $P.last()[0]) < 0.5 && Math.abs($P.box($menu0).top - $P.last()[1]) < 0.5 && $more.getAttribute('aria-expanded') === 'false'"

# 右键菜单没有按钮，跟着的是点的那一处：别处滚不收，那一处滚走了才收
ab eval "window.__scrolled = 0; window.dispatchEvent(new Event('resize'));
  const box = document.createElement('div'); box.id = 'ds-aside'; box.innerHTML = '<div style=\"height: 400px\"></div>';
  box.style.cssText = 'position: fixed; left: 0; bottom: 0; width: 40px; height: 40px; overflow: auto'; document.body.append(box);
  box.addEventListener('scroll', () => window.__scrolled++); box.scrollTop = 200; true" >/dev/null
expect "右键菜单开着，旁边那一栏滚了" "window.__scrolled > 0"
check "别处滚了一下：右键菜单还开着（防：右键一条，左栏自己滚一下菜单就没了）" "$P.menus().length === 1"
ab eval "document.getElementById('ds-aside').remove(); window.scrollBy({ top: 60, behavior: 'instant' }); true" >/dev/null
expect "右键点的那一处跟着页面滚走：右键菜单收起（防：菜单停在半空，指着另一条）" "$P.menus().length === 0"

# —— 靠窗口边往里弹（docs/adr/0003）
menus_gone
ab eval "$P.contextAt(document.documentElement.clientWidth - 4, document.documentElement.clientHeight - 4)" >/dev/null; sleep 0.3
check "贴着窗口右下角点右键：菜单往左上翻，整个在窗口里（离边至少 sp-8）" "$P.menus().length === 1 && $P.inside($menu0, $P.px('--sp-8')) && $P.box($menu0).bottom <= document.documentElement.clientHeight - 4"
mouse_at "$P.menuItem('排序方式')"; sleep 0.4
check "靠右边时下一级翻到左边，也不出窗口" "$P.menus().length === 2 && $P.box($menu1).right <= $P.box($menu0).left + $P.px('--sp-4') + 0.5 && $P.inside($menu1, $P.px('--sp-8'))"

# —— 右键列表的行：没选中的那条画一圈框，选中不变
# 下一级还开着：第一下 Esc 收下一级，第二下才关菜单（少按一下的话，下面这句要白等满 25 秒）
ab press Escape >/dev/null; ab press Escape >/dev/null; menus_gone
mouse_to "$P.row(3)"
ab eval "window.__selectedBefore = JSON.stringify($P.rows().map((r) => r.getAttribute('data-selected')))" >/dev/null
right_click; sleep 0.2
check "右键没选中的那一行：它外面一圈强调色的框，选中的还是原来那几行" "$P.row(3).hasAttribute('data-context') && getComputedStyle($P.row(3), '::before').boxShadow === $P.shadow('--sh-context') && JSON.stringify($P.rows().map((r) => r.getAttribute('data-selected'))) === window.__selectedBefore"
ab press Escape >/dev/null
expect "菜单关掉：框没了" "!$P.row(3).hasAttribute('data-context') && getComputedStyle($P.row(3), '::before').boxShadow === 'none'"
menus_gone
mouse_at "$P.selectedRow()"; right_click; sleep 0.2
check "右键选中的那一行：不画框（选中的灰块就是它）" "$P.selectedRow().hasAttribute('data-context') && getComputedStyle($P.selectedRow(), '::before').boxShadow === 'none'"
ab press Escape >/dev/null; menus_gone

# —— 下拉选择
select="$P.\$('.select')"
mouse_to "$select"; click; sleep 0.3
check "点下拉选择：开出菜单，停在现在选的「电脑空闲时」上、它打着勾，读屏念成几个里选一个" "$P.menus().length === 1 && $P.lit() === '电脑空闲时' && $P.menuItem('电脑空闲时').getAttribute('aria-checked') === 'true' && $P.menuItem('电脑空闲时').getAttribute('role') === 'menuitemradio' && $select.getAttribute('aria-expanded') === 'true'"
ab press ArrowDown >/dev/null; ab press Enter >/dev/null
expect "按 ↓ 再按 ↩：换成「每 6 小时」，焦点回到下拉选择，读屏念的也跟着换" "$select.textContent === '每 6 小时' && document.activeElement === $select && $select.getAttribute('aria-label') === '什么时候整理：每 6 小时'"
menus_gone
ab press ArrowDown >/dev/null; sleep 0.2
check "焦点在下拉选择上按 ↓：也能打开，停在现在选的那一项" "$P.menus().length === 1 && $P.lit() === '每 6 小时'"
ab press Escape >/dev/null; menus_gone
off="$P.\$\$('.select')[1]"
mouse_to "$off"; click; sleep 0.3
check "用不上的下拉选择：点不开，字是灰的" "$P.menus().length === 0 && $off.disabled && getComputedStyle($off).color === $P.token('--c-text-3')"
mouse_away

no_page_errors "零件：菜单怎么关、靠边、右键、下拉选择"
fi

if section 4 悬停说明; then
# —— 悬停说明（原型的「提示框看得见」改写过来）
tipA="$P.part('tip-a')"
tipB="$P.part('tip-b')"
mouse_away
ab eval "$P.watchTip()" >/dev/null
mouse_to "$tipA"
check "停在只有图标的按钮上：刚停下时说明还没出（不是一碰就冒）" "(() => { const wait = $P.tipWait('tip-a'); return wait === null || wait >= 500; })()"
# 停够以后等它出来再看：CI 的虚拟机和本机共用处理器，机器忙时 0.7 秒整还没画出来（2026-11-11 撞上过两回）；不是一碰就冒由上一条守着。
# 等了还不出（2026-11-11 又撞上一回，等了 26 秒），把当时的样子和收起说明的那些事一起印出来
sleep 0.7
# 顺带核对记下的间隔（不到 0.5 秒是一碰就冒；记不下来是 null，上面那条就成了白查）
expect "停够 0.6 秒：出说明，写着名字和更淡的快捷键，在按钮正下方居中；从停上去到出来至少隔了 0.5 秒" "$P.tipOn() && $P.tipWait('tip-a') >= 500 && $P.tip().firstChild.textContent === '标星' && $P.tip().querySelector('kbd').textContent === 'S' && getComputedStyle($P.tip().querySelector('kbd')).color === $P.token('--c-tip-key') && $P.box($P.tip()).top > $P.box($tipA).bottom && Math.abs($P.box($P.tip()).left + $P.box($P.tip()).width / 2 - $P.box($tipA).left - $P.box($tipA).width / 2) < 1" || { print -r -- "悬停说明当时：$(ab eval "$P.tipReport($tipA)")"; false; }
mouse_at "$tipB"
check "挪到旁边的按钮：马上换过去，不再等" "$P.tipOn() && $P.tip().firstChild.textContent === '放进分类'"
mouse_away
check "鼠标离开：说明收起" "!$P.tipOn()"
mouse_at "$tipA"; sleep 0.7
ab mouse down >/dev/null
check "按下鼠标：说明马上收起" "!$P.tipOn()"
ab mouse up >/dev/null; sleep 0.8
check "点过的按钮，鼠标没离开就不再出" "!$P.tipOn()"
mouse_away
ab eval "$tipA.scrollIntoView({ block: 'end', behavior: 'instant' }); $P.watchTip(); $P.scrolled()" >/dev/null
mouse_at "$tipA"; sleep 0.7
expect "靠窗口底边的按钮：说明出在上方，不出窗口" "$P.tipOn() && $P.tip().dataset.side === 'above' && $P.box($P.tip()).bottom < $P.box($tipA).top && $P.inside($P.tip(), $P.px('--sp-8'))" || { print -r -- "悬停说明当时：$(ab eval "$P.tipReport($tipA)")"; false; }
mouse_away
mouse_to "$P.part('context-area')"
mouse_at "$P.part('context-area'), 0.9"; right_click; sleep 0.3
mouse_at "$tipA"; sleep 0.8
check "菜单开着时：停在按钮上也不出说明" "$P.menus().length === 1 && !$P.tipOn()"
ab press Escape >/dev/null; menus_gone
mouse_away

no_page_errors "零件：悬停说明"
fi

if section 5 小面板和搜索面板; then
# —— 小面板（第 13 张工单）：贴着按钮展开，一打开焦点就在输入框里；点外面、Esc 关掉，焦点回到按钮；再点一下按钮收起
panelBtn="$P.part('panel-button')"
ab eval "$panelBtn.scrollIntoView({ block: 'center', behavior: 'instant' }); $panelBtn.click()" >/dev/null
expect "点「放进分类」：贴着按钮下面开小面板，浅玻璃、浮层的影子，宽是 panel-w" "(() => { const p = document.querySelector('.panel'); if (!p) return false; const s = getComputedStyle(p); return p.getBoundingClientRect().top >= $panelBtn.getBoundingClientRect().bottom && p.offsetWidth === $P.px('--panel-w') && s.backdropFilter !== 'none'; })()"
expect "一打开焦点就在面板的搜索框里，不用先点一下（防：面板还藏着时聚焦，焦点落空）" "document.querySelector('.panel')?.contains(document.activeElement) && document.activeElement.tagName === 'INPUT'"
expect "读屏软件知道它是一个叫「放进分类」的面板，按钮说它开着" "document.querySelector('.panel').getAttribute('role') === 'dialog' && document.querySelector('.panel').getAttribute('aria-label') === '放进分类' && $panelBtn.getAttribute('aria-expanded') === 'true'"
ab press Escape >/dev/null
expect "Esc：关掉，焦点回到按钮" "!document.querySelector('.panel') && document.activeElement === $panelBtn && $panelBtn.getAttribute('aria-expanded') === 'false'"
ab eval "$panelBtn.click()" >/dev/null
expect "再开" "!!document.querySelector('.panel')"
ab eval "$panelBtn.click()" >/dev/null
expect "再点一下按钮：收起（不是关了又开）" "!document.querySelector('.panel')"
ab eval "$panelBtn.click()" >/dev/null
expect "又开" "!!document.querySelector('.panel')"
mouse_to "$P.part('context-area')"; ab mouse down >/dev/null; ab mouse up >/dev/null
expect "点面板外面：关掉" "!document.querySelector('.panel')"
mouse_away

# —— 搜索面板、⌘K 的框（第 18 张工单）：弹在窗口上方正中、浮起来的玻璃，背后不压暗；点外面关掉，淡出画完才拿掉
paletteBtn="$P.part('palette-button')"
ab eval "$paletteBtn.scrollIntoView({ block: 'center', behavior: 'instant' }); $paletteBtn.click()" >/dev/null
expect "点「打开面板」：弹在窗口上方正中，宽是 palette-w，离顶 palette-drop，浮起来的玻璃" "(() => { const p = document.querySelector('.palette'); if (!p) return false; const b = p.getBoundingClientRect(), s = getComputedStyle(p); return Math.abs(b.left + b.width / 2 - innerWidth / 2) < 1 && Math.abs(b.width - $P.px('--palette-w')) < 1 && Math.abs(b.top - innerHeight * 0.14) < 1 && s.backdropFilter !== 'none'; })()"
check "背后不压暗（和确认框不一样：面板只是写个条件，背后的页面还看得清）" "getComputedStyle(document.querySelector('.palette-wrap')).backgroundColor === 'rgba(0, 0, 0, 0)'"
check "读屏软件知道它是一个对话框，有名字；下面一列挑着第一个" "document.querySelector('.palette').getAttribute('role') === 'dialog' && document.querySelector('.palette').getAttribute('aria-label') === '面板的样子' && document.querySelector('.palette-row[aria-selected=true]')?.textContent.startsWith('生图提示词')"
ab eval "document.querySelectorAll('.palette-row')[2].dispatchEvent(new MouseEvent('mousemove', { bubbles: true }))" >/dev/null
expect "鼠标移到第三行：挑着它，垫灰" "document.querySelectorAll('.palette-row')[2].dataset.hi !== undefined && getComputedStyle(document.querySelectorAll('.palette-row')[2]).backgroundColor !== 'rgba(0, 0, 0, 0)'"
check "组名是一行灰色小字；⌘K 那种一行：名字下面一行灰字，右边一颗键帽（第 19 张工单）" "(() => { const h = document.querySelector('.palette-h'), rows = document.querySelectorAll('.palette-row'), star = rows[3], cat = rows[4]; return getComputedStyle(h).whiteSpace === 'nowrap' && getComputedStyle(h).color !== getComputedStyle(star).color && star.querySelector('.keycap')?.textContent === 'S' && star.lastElementChild === star.querySelector('.keycap') && cat.querySelector('.palette-text .palette-note')?.textContent === '分类 · 132 条推文' && cat.querySelector('.palette-note').getBoundingClientRect().top >= cat.querySelector('.palette-t').getBoundingClientRect().bottom - 1; })()"
# 点之前先盯着：一挂上「在淡出」就记下那一刻接不接点击。点完另起一回再看，机器忙时那一回来得比淡出还晚，面板已经拿掉了（待定第 19 张）
ab eval "(() => { const wrap = document.querySelector('.palette-wrap'); window.__leaving = false; const watch = new MutationObserver(() => { if (wrap.dataset.leaving === undefined) return; window.__leaving = getComputedStyle(wrap).pointerEvents === 'none'; watch.disconnect(); }); watch.observe(wrap, { attributes: true, attributeFilter: ['data-leaving'] }); wrap.dispatchEvent(new MouseEvent('mousedown', { bubbles: true })); return true; })()" >/dev/null
expect "点面板外面：开始淡出，不再接点击（防：关了还挡着背后的页面）" "window.__leaving === true"
expect "淡出画完拿掉" "!document.querySelector('.palette-wrap')"
no_page_errors "零件：小面板和搜索面板"
fi
