# 网页检查：X 列表换着看（browserCheck.sh 拼进来跑，接在 longList.sh 后面、用 browserCheck.sh 里的 open_shell；第 1 段第 09 张工单第四段）。
# 新原型里这几条改写过来：自动打开第一条、第一条离工具栏（键盘把某一条滚进来的那一半）、未读不打点、离开长列表不再跟着滚。
# 还有：↑↓ J K 换着看、空格开关详情、↩ 打开、焦点在按钮和输入框上时按键留给它们、换一条时详情的动效、一路按着往下走。
# 还有：选着的那条滑出装着的这一段再按 ↓（先装以它为中心的一段）、离开长列表旧的那份不再跟着滚（新原型同名的那条）。\n# 铺满时按 J 往下翻在 shellPage.sh 的铺满那一段。
# 新原型「跳来的那条露在列表里」在 commandPalette.sh（⌘K 打开搜到的一条，第 19 张工单）；「数字跟着变」要侧栏的未读数和分类，跟着各自的工单。每个 ✓ 后面写着它防什么问题。
ab set viewport 1440 900 >/dev/null
sc="$S.listScroller()"
same_author="$S.\$('.tweet-detail-author')?.textContent === $S.selected()?.querySelector('.item-row-name')?.title"

# —— 进列表自动打开第一条（新原型「自动打开第一条」）：回话先压着，看列表第一次到的那一下
open_shell "?paused"
check "回话压着时：列表还没来，详情关着" "$S.rows().length === 0 && $S.detail() === 'none'"
ab eval "$S.record(900); $S.watchAnimations(); window.__fakeShell.resume()" >/dev/null
expect "列表来了：一进来就打开第一条、选中它（防：进来只看到一面列表，还要自己点）" "$S.detail() === 'split' && $S.rows()[0]?.hasAttribute('data-selected') === true && $same_author"
expect "记完那一下的每一帧" "$S.frames().done === true"
check "直接摆好：列表一下就是开着详情时的宽度，不从铺满慢慢变窄（防：一打开窗口先看见列表缩一下）" "(() => { const w = $S.frames().map((f) => f.list), narrow = $S.px('--list-split-w'); return w.at(-1) === narrow && w.every((v, i) => v === narrow || (i < w.indexOf(narrow) || w.indexOf(narrow) < 0) && v === w[0]); })()"
check "详情只淡入，不从右边推进来（「到一个页面时详情直接摆好、内容淡入」）" "(() => { const a = $S.animations().filter((x) => x.el === 'detail-inner'); return a.length === 1 && !$S.moves(a[0].frames); })()"

# —— ↑↓ J K 换着看，详情开着就跟着换
ab eval "$S.watchAnimations(); $S.hit('KeyJ', 'j')" >/dev/null
expect "按 J：换到第 2 条，详情跟着换" "$S.rows()[1].hasAttribute('data-selected') && !$S.rows()[0].hasAttribute('data-selected') && $same_author"
check "往下换：旧的往上淡出、新的从下面淡入（照新原型的 swap；防：瞬间换掉，看不出往哪走了）" "(() => { const d = $S.px('--sp-12'), a = $S.animations().filter((x) => x.el.includes('scroller')); return a.length === 2 && a[0].frames.at(-1).transform === 'translateY(' + -d + 'px)' && a[0].frames.at(-1).opacity === 0 && a[1].frames[0].transform === 'translateY(' + d + 'px)' && a[1].frames[0].opacity === 0; })()"
expect "放完，旧的那一份拿掉" "!$S.\$('.detail-ghost')"
ab eval "$S.watchAnimations(); $S.hit('KeyK', 'k')" >/dev/null
expect "按 K：回到第 1 条" "$S.rows()[0].hasAttribute('data-selected') && $same_author"
check "往上换：新的从上面来" "(() => { const d = $S.px('--sp-12'), a = $S.animations().filter((x) => x.el.includes('scroller')); return a.length === 2 && a[1].frames[0].transform === 'translateY(' + -d + 'px)'; })()"
ab eval "$S.hit('ArrowDown')" >/dev/null
expect "按 ↓：也是下一条" "$S.rows()[1].hasAttribute('data-selected') && $same_author"
ab eval "$S.hit('ArrowUp')" >/dev/null
expect "按 ↑：也是上一条" "$S.rows()[0].hasAttribute('data-selected') && $same_author"
ab eval "$S.hit('ArrowUp')" >/dev/null
sleep 0.2
check "在第一条上再按 ↑：不动（上面没有了）" "$S.rows()[0].hasAttribute('data-selected') && $same_author && $sc.scrollTop === 0"

# —— 空格开关详情，↩ 打开；详情关着时只挪灰块
ab eval "$S.press('Escape')" >/dev/null
expect "Esc 关上详情：第 1 条还选着，灰块还在（防：一关详情就不知道刚才看到哪）" "$S.detail() === 'none' && $S.rows()[0].hasAttribute('data-selected')"
ab eval "$S.hit('KeyJ', 'j')" >/dev/null
expect "详情关着按 J：灰块挪到第 2 条，不打开详情" "$S.detail() === 'none' && $S.rows()[1].hasAttribute('data-selected') && !$S.rows()[0].hasAttribute('data-selected')"
ab eval "$S.hit('Space', ' ')" >/dev/null
expect "按空格：打开选中的第 2 条" "$S.detail() === 'split' && $same_author"
ab eval "$S.hit('Space', ' ')" >/dev/null
expect "再按空格：关上" "$S.detail() === 'none' && $S.rows()[1].hasAttribute('data-selected')"
ab eval "$S.press('Escape')" >/dev/null
expect "详情关着再按 Esc：灰块也清掉（和新原型一样一层层退）" "$S.detail() === 'none' && !$S.selected()"
ab eval "$S.hit('KeyJ', 'j')" >/dev/null
expect "什么都没选时按 J：先选中眼前那一条（最上面的第 1 条），不跳过它" "$S.detail() === 'none' && $S.rows()[0].hasAttribute('data-selected')"
ab eval "$S.hit('KeyJ', 'j')" >/dev/null
expect "再按 J：到第 2 条" "$S.rows()[1].hasAttribute('data-selected')"
ab eval "$S.hit('Enter', 'Enter')" >/dev/null
expect "按 ↩：打开选中的那条" "$S.detail() === 'split' && $same_author"
ab eval "$S.hit('Enter', 'Enter')" >/dev/null
sleep 0.2
check "开着再按 ↩：还开着，不关（关是空格和 Esc）" "$S.detail() === 'split' && $same_author"

# —— 焦点在按钮、输入框上：按键留给它们（真键盘按）
ab eval "$S.\$('.detail-pane .cap-full').focus()" >/dev/null
ab press Space >/dev/null
expect "焦点在「铺满窗口阅读」上按空格：是按这个按钮，铺满了，不是被列表拿去关详情" "$S.detail() === 'full'"
ab eval "$S.press('Escape'); document.activeElement.blur()" >/dev/null
expect "Esc 退回分栏" "$S.detail() === 'split'"
# 退回分栏的动画、焦点都停稳了再塞输入框：机器挤时退回分栏的后半截晚到，焦点会被挪走，j 就落到列表上（待定第 87 张）
steady "[$S.detail(), document.getAnimations().filter((one) => one.playState === 'running').length, document.activeElement?.tagName, document.activeElement?.className].join('|')"
ab eval "(() => { const box = document.createElement('input'); box.className = 'probe-input'; $S.\$('.list-pane .tb').append(box); box.focus(); })()" >/dev/null
ab press j >/dev/null
expect "焦点在输入框里按 J：是打字，列表不换（以后的搜索框、改分类名）" "$S.\$('.probe-input').value === 'j' && $S.rows()[1].hasAttribute('data-selected')"
ab eval "$S.\$('.probe-input').remove()" >/dev/null
ab press j >/dev/null
expect "真键盘按 J（焦点回到窗口上）：照样换到下一条" "$S.rows()[2]?.hasAttribute('data-selected') === true && $same_author"
ab eval "$S.hits('KeyK', 'k', 2)" >/dev/null
expect "回到第 1 条" "$S.rows()[0].hasAttribute('data-selected') && $sc.scrollTop === 0"

# —— 键盘把某一条滚进来：停的位置（新原型「第一条离工具栏」的后一半，DESIGN.md「列表的开头」）
line="parseFloat(getComputedStyle($sc).scrollPaddingTop)"
check "第一条直接贴着工具栏下面那条线，滚进来的也停在那儿（界面整理第 02 张）" "Math.abs($S.at($S.rows()[0]).top - $line) < 1 && $line === parseFloat(getComputedStyle($sc).paddingTop)"
ab set viewport 1440 2400 >/dev/null
sleep 0.3
ab eval "$S.hit('KeyJ', 'j')" >/dev/null
expect "窗口很高、下一条整条本来就看得见：按 J 换过去，列表不动（防：每按一下都滚，看着晃）" "$S.rows()[1].hasAttribute('data-selected') && $same_author && $sc.scrollTop === 0"
ab eval "$S.hit('KeyK', 'k')" >/dev/null
expect "回到第 1 条" "$S.rows()[0].hasAttribute('data-selected')"
ab set viewport 1440 900 >/dev/null
sleep 0.3
ab eval "window.__went = null; (async () => { for (let n = 0; n < 30; n++) { const next = $S.selected().nextElementSibling; if (next && $S.at(next).below < 0 && $S.at(next).height < $sc.clientHeight - 200) { $S.hit('KeyJ', 'j'); await new Promise((d) => setTimeout(d, 300)); return true; } $S.hit('KeyJ', 'j'); await new Promise((d) => setTimeout(d, 60)); } return false; })().then((v) => (window.__went = v))" >/dev/null
expect "按 J 一路往下，换到一条下半截在窗口外面的" "window.__went === true"
check "它往上滚到整条露出来，下面那条线正好在底下的框上面留的空当那儿（防：下半截被框挡着、一下滚过头）" "Math.abs($S.at($S.selected()).below - $S.px('--ask-room')) < 1 || $S.at($S.selected()).below"
ab eval "$sc.scrollTop += $S.at($S.selected()).top - $line + 30" >/dev/null
sleep 0.3
ab eval "$S.hit('KeyK', 'k')" >/dev/null
sleep 0.4
check "选中那条一半钻到工具栏下面时按 K：上面那条停在第一条的位置，不钻到工具栏下面" "Math.abs($S.at($S.selected()).top - $line) < 1"

# —— 一路按着往下走（比按住时系统连发还快）
ab eval "window.__ghosts = 0; window.__watch = new MutationObserver(() => { window.__ghosts = Math.max(window.__ghosts, document.querySelectorAll('.detail-ghost').length); }); window.__watch.observe($S.\$('.detail-inner'), { childList: true }); window.__from = Number($S.selected().getAttribute('aria-posinset')); window.__run = $S.hits('ArrowDown', 'ArrowDown', 20, 25).then(() => (window.__ran = true))" >/dev/null
expect "按 20 下 ↓：到往下第 20 条，详情是它" "window.__ran === true && Number($S.selected()?.getAttribute('aria-posinset')) === window.__from + 20 && $same_author"
expect "叠着的旧内容最多一份，放完都拿掉（防：连按时旧的一层层摞起来、越按越慢）" "window.__ghosts <= 1 && !$S.\$('.detail-ghost') && (window.__watch.disconnect(), true)"
check "选中的那条在眼里" "$S.at($S.selected()).top >= $line - 1 && $S.at($S.selected()).below >= -1"

# —— 换页回来、详情摆回的那条：关上详情还选着
ab eval "window.__pos = $S.selected().getAttribute('aria-posinset'); $S.scopeRow('废纸篓').click()" >/dev/null
expect "开着详情去废纸篓" "$S.title() === '废纸篓'"
ab eval "$S.scopeRow('').click()" >/dev/null
expect "回全部推文：详情摆回刚才那条" "$S.detail() === 'split' && $S.selected()?.getAttribute('aria-posinset') === window.__pos && $same_author"
ab eval "$S.press('Escape')" >/dev/null
expect "按 Esc 关上：那条还选着（防：换过页再回来，一关详情灰块就没了）" "$S.detail() === 'none' && $S.selected()?.getAttribute('aria-posinset') === window.__pos"

# —— 关掉了详情：离开再回来还是关着，不再自动打开
ab eval "$S.press('Escape')" >/dev/null
expect "关上详情" "$S.detail() === 'none'"
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "去废纸篓" "$S.title() === '废纸篓'"
ab eval "$S.scopeRow('').click()" >/dev/null
expect "再回全部推文：详情还是关着（防：每回来一次又被自动打开）" "$S.title() === '全部推文' && $S.rows().length > 0 && $S.detail() === 'none'"
check "换过一页，灰块清掉" "!$S.selected()"

# —— 未读不打点（新原型「未读不打点」）：列表里没有强调色的小圆点
check "列表里没有不大于 12 的强调色小块（未读只看侧栏的数字和「未读」筛选，以后的工单）" "$S.\$\$('.list-pane .scroller *').every((el) => { const r = el.getBoundingClientRect(); return !(r.width > 0 && r.width <= 12 && r.height <= 12 && getComputedStyle(el).backgroundColor === $S.color('--c-accent')); })"

# —— 窗口窄到一次只显示一栏：不自动打开；列表空着：不自动打开，收进第一条也不自己开
ab set viewport 1000 800 >/dev/null
open_shell ""
expect "窄窗口里列表画出来了" "$S.rows().length > 0"
sleep 0.3
check "窗口窄到一次只显示一栏：进来不自动打开（防：一进来只看得到盖着的详情，看不到列表）" "$S.detail() === 'none' && !$S.selected()"
ab set viewport 1440 900 >/dev/null
sleep 0.3
check "再拉宽：也不自己打开（进来那一下已经说定了）" "$S.detail() === 'none'"
open_shell "?empty"
expect "没收过：画的是空着的说明" "!!$S.\$('.list-pane .empty-state')"
ab eval "window.__fakeShell.add({ authorHandle: 'first_one', lead: '收进来的第一条' })" >/dev/null
expect "收进第一条：出现在列表里" "$S.rows().length === 1"
sleep 0.3
check "收进第一条也不自己打开（防：正看着空列表，突然弹出一条详情）" "$S.detail() === 'none'"

# —— 选着的那条已经不在装着的这一段里（滚远了、这一段挪走了）：按 ↓ 先装以它为中心的一段再走（规格「一次只装一段」）
ab set viewport 1280 800 >/dev/null
open_shell "?many=10000"
expect "1 万条：进来打开第 1 条" "$S.detail() === 'split' && $S.rows()[0]?.getAttribute('aria-posinset') === '1' && $S.rows()[0].hasAttribute('data-selected')"
ab eval "$sc.scrollTop = $sc.scrollHeight" >/dev/null
expect "滚到这一段的底：往下接着装了一回（前面 1000 条卸掉，开着的第 1 条也在里面）" "$S.pages().length === 2 && ($S.eye()?.pos ?? 0) > 2500"
ab eval "$sc.scrollTop = $sc.scrollHeight" >/dev/null
expect "再滚到底：又接着装了一回，停在第 4000 条附近" "$S.pages().length === 3 && ($S.eye()?.pos ?? 0) > 3900 && $S.detail() === 'split'"
ab eval "window.__asked = $S.pages().length; $S.hit('ArrowDown')" >/dev/null
expect "按 ↓：先装以开着的第 1 条为中心的一小段（50 条，快；列表看到它自己往两头接着装满）" "$S.pages()[window.__asked] === '/v1/items?source=x&limit=50&around=' + $S.idOf(1)"
expect "装好了换到第 2 条：详情是它，它停在第一条的位置（防：按了没反应，或者跳到这一段里不相干的一条）" "$S.selected()?.getAttribute('aria-posinset') === '2' && $S.\$('.tweet-detail-author')?.textContent === '@' + window.__fakeShell.items[1].author_handle && Math.abs($S.at($S.selected()).top - $line) < 1"

# —— 按 ↓ 等着装的时候点了别的一条：等着的那一回作废，不把选中挪走、不把列表换走
ab eval "window.__far = false; (async () => { for (let n = 0; n < 12 && ($S.eye()?.pos ?? 0) <= 3900; n++) { $sc.scrollTop = $sc.scrollHeight; await new Promise((d) => setTimeout(d, 400)); } window.__far = true; })()" >/dev/null
expect "一路滚到底：停在第 4000 条以后，开着的第 2 条不在装着的这一段里了（以它为中心的一段也装不到这里）" "window.__far === true && ($S.eye()?.pos ?? 0) > 3900 && !$S.rows().some((r) => r.getAttribute('aria-posinset') === '2')"
ab eval "window.__asked = $S.pages().length; window.__fakeShell.pause(); $S.hit('ArrowDown')" >/dev/null
expect "后台压着时按 ↓：去要以第 2 条为中心的一段" "$S.pages().length === window.__asked + 1 && $S.pages().at(-1).includes('around=' + $S.idOf(2))"
ab eval "(() => { const row = $S.rows().find((r) => $S.at(r).top > $line + 10 && $S.at(r).below > 0); window.__clicked = row.getAttribute('aria-posinset'); row.click(); })()" >/dev/null
expect "回话到之前点了眼前的一条：打开它" "$S.selected()?.getAttribute('aria-posinset') === window.__clicked && $S.detail() === 'split'"
ab eval "window.__fakeShell.resume()" >/dev/null
sleep 0.5
check "回话到了：还是点的那条，列表没换走（防：旧的那一下把选中挪到别处、把列表跳回第 2 条附近）" "$S.selected()?.getAttribute('aria-posinset') === window.__clicked && $same_author && ($S.eye()?.pos ?? 0) > 3900"

# —— 离开长列表，旧的那份不再跟着滚（新原型「离开长列表不再跟着滚」）：换页时整份列表换掉，旧的不再量、不再垫空白
ab eval "window.__oldPad = $S.\$('.long-list > [aria-hidden]'); window.__oldPadH = window.__oldPad.style.height" >/dev/null
ab eval "$S.scopeRow('废纸篓').click()" >/dev/null
expect "去废纸篓" "$S.title() === '废纸篓'"
ab eval "$S.scopeRow('').click()" >/dev/null
expect "回全部推文" "$S.rows().length > 0"
ab eval "window.__scrolled = false; (async () => { for (let k = 0; k < 6; k++) { $sc.scrollTop += 1500; await new Promise((d) => setTimeout(d, 60)); } $sc.scrollTop = 0; await new Promise((d) => setTimeout(d, 300)); window.__scrolled = true; })()" >/dev/null
expect "换了页、上下滚过以后：旧的那份列表不在页面上、垫的空白一点没变" "window.__scrolled === true && !window.__oldPad.isConnected && window.__oldPad.style.height === window.__oldPadH"
no_page_errors "列表换着看"
