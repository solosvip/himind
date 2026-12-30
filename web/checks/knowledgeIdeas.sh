# 网页检查：选题写没写过、还来不来得及（browserCheck.sh 拼进来跑，自己开页）。编的二十四条照 fakeIdeas.ts 数：未写 18（最后两条日子过了）、已写 4、已过时 2。
# 列表里点一下就标、撤得回；已写的带上发在哪；只看一种、只看标星的；它自己那一页也能标。图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
D=window.__ideas
source $here/lib/knowledgePages.zsh

# 打开选题那张列表；$1 是窗口多大，$2 是页面地址里再带的参数
to_ideas() {
  to_kb "${2-}" knowledgeIdeasHelpers.js
  ab set viewport ${1%x*} ${1#*x} >/dev/null
  to_page '[data-kb-row=d0000000004]' '.kb-pi, .list-pane .empty-state'
}

if section 1 标写没写过; then
to_ideas 1440x900
check "选题：一打开只列未写的，左栏和标题后面写的都是这个数（防：写过的混在里面，挑着挑着又挑到它）" \
  "$D.counts() === '18 18' && $D.cards().every((_, i) => $D.state(i).startsWith('未写'))"
ab screenshot "$shots/知识库-选题-未写.png" >/dev/null 2>&1

# 只用键盘标成已过时
ab eval "window.__was = $D.keys(); window.__top = $D.top(0); $D.button().focus()" >/dev/null
ab press Enter >/dev/null
expect "按回车打开小面板：三行里挑着现在这一种，光标已经在贴链接的框里（防：还要再点一下才贴得进去）" \
  "($D.rows() === '未写‹✓ 已写 已过时' && document.activeElement === $D.field()) || $D.rows()"
ab press ArrowDown >/dev/null
ab press ArrowDown >/dev/null
ab press Enter >/dev/null
expect "↓ 挑到「已过时」、回车：这条走了，下一条补到头一个，两处的数一起少一个，右下角能撤销（防：标完还留在眼前，或者手滑了回不来）" \
  "($D.keys()[0] === window.__was[1] && $D.counts() === '17 17' && $D.said() === '已标为「已过时」' && $D.act().textContent === '撤销') \
    || [$D.keys()[0], $D.counts(), $D.said()].join()"
expect "焦点落在补上来那条的同一颗按钮上（防：标完一条，键盘又从头走起）" "!$D.panel() && document.activeElement === $D.button()"
expect "头一条的题目还在原来那么高，第二条紧跟在它下面（防：标一条，整页跳一下，或者中间留一截空）" \
  "(!$D.q('.kb-pi[data-leaving]') && $D.top(0) === window.__top && Math.abs($D.top(1) - $D.top(0) - $D.cards()[0].offsetHeight) <= 1) \
    || [window.__top, $D.top(0), $D.top(1), $D.cards()[0].offsetHeight].join()"
ab eval "$D.act().click()" >/dev/null
expect "「撤销」：回到原来的地方（防：撤了排到最后，找不着）" "$D.keys()[0] === window.__was[0] && $D.counts() === '18 18'"

# 贴上链接就是已写
ab eval "$D.button().click()" >/dev/null
expect "再打开一回" "document.activeElement === $D.field()"
ab keyboard type "https://mp.weixin.qq.com/s/mine" >/dev/null
check "贴了链接，勾就到「已写」那一行（防：贴完不知道会标成什么）" "$D.rows() === '未写 已写‹✓ 已过时' || $D.rows()"
ab press Enter >/dev/null
expect "回车：标成已写" "$D.counts() === '17 17' && $D.said() === '已标为「已写」'"
ab eval "$D.show('已写')" >/dev/null
expect "切到「已写」：刚标的在头一个，写着哪天标的、发在公众号（防：写过的找不着发在哪）" \
  "($D.keys()[0] === window.__was[0] && $D.keys().length === 5 && /^已写 \\d+月\\d+日$/.test($D.state()) && $D.link() === '公众号') \
    || [$D.keys(), $D.state(), $D.link()].join()"
check "标题后面跟着换成这一种的数，左栏还是没写的（防：两处的数看着对不上哪个是哪个）" "$D.counts() === '17 5' || $D.counts()"
ab screenshot "$shots/知识库-选题-已写.png" >/dev/null 2>&1
ab eval "$D.q('.kb-idea-link').click()" >/dev/null
check "点「公众号」打开发出去的那一篇，人还在这张列表上" \
  "window.__fakeShell.sent.filter((one) => one.type === 'open').at(-1)?.url === 'https://mp.weixin.qq.com/s/mine' && $D.cards().length === 5"

# 网址写错了
ab eval "$D.button().click()" >/dev/null
expect "已写的再打开：框里是原来那个链接，整段选着，贴新的就换掉" \
  "$D.field()?.value === 'https://mp.weixin.qq.com/s/mine' && $D.field().selectionEnd - $D.field().selectionStart === $D.field().value.length"
ab keyboard type "还没发" >/dev/null
ab press Enter >/dev/null
expect "网址写错：小面板留着、框红一圈、打的字还在，右下角说为什么（防：关掉了，还当存上了）" \
  "($D.field()?.getAttribute('aria-invalid') === 'true' && $D.field().value === '还没发' && $D.said() === '无法保存发布链接：这不是一个网址') || $D.said()"
ab screenshot "$shots/知识库-选题-网址写错.png" >/dev/null 2>&1
ab press Escape >/dev/null
expect "Esc：不改了，还是原来那个链接" "!$D.panel() && $D.link() === '公众号'"
no_page_errors "知识库：标选题写没写过"
fi

if section 2 点到别处和它自己那一页; then
to_ideas 1440x900
ab eval "window.__was = $D.keys(); $D.button().click()" >/dev/null
expect "打开小面板" "document.activeElement === $D.field()"
ab eval "window.dispatchEvent(new Event('blur'))" >/dev/null
sleep 0.3
check "换到别的软件：小面板还开着（防：去浏览器里拷贝链接，回来面板没了）" "!!$D.panel()"
ab keyboard type "还没发" >/dev/null
ab eval "document.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true })); $D.q('.kb-pi-open', $D.cards()[2]).click()" >/dev/null
expect "打到一半点进另一条：没存成说一句，能「接着改」（防：以为标上了）" \
  "(!!$D.q('.kb-en h1') && $D.said() === '无法标为「已写」：这不是一个网址' && $D.act()?.textContent === '接着改') || $D.said()"
ab eval "window.__there = $D.q('.kb-en h1').textContent; $D.act().click()" >/dev/null
expect "「接着改」：回到刚才那一条，小面板开着，打过的字还在（防：按了没反应，或者改到别的条目上）" \
  "$D.q('.kb-en h1').textContent !== window.__there && $D.q('.kb-en .kb-idea-state')?.dataset.idea === window.__was[0] && $D.field()?.value === '还没发'"
ab press Escape >/dev/null
expect "Esc 收起" "!$D.panel()"

# 它自己那一页也能标；标完它离开了未写那张列表，上一条、下一条还照原来的
to_ideas 1440x900
ab eval "window.__was = $D.keys(); $D.q('.kb-pi-open', $D.cards()[1]).click()" >/dev/null
expect "它自己那一页：题目上面写着状态（防：打开看完了，还得退回列表才能标）" "$D.q('.kb-en .kb-idea-state')?.dataset.idea === window.__was[1] && !document.querySelector('.kb-walk')"
ab eval "$D.q('.kb-en .kb-idea-state').click()" >/dev/null
expect "打开小面板" "!!$D.panel()"
ab eval "$D.choose('已过时')" >/dev/null
expect "标了就换成新的，写着哪天标的；左栏的数跟着少" \
  "(/^已过时 \\d+月\\d+日$/.test($D.q('.kb-en .kb-idea').innerText.replace(/\\s+/g, ' ')) && $D.counts().startsWith('17 ')) || $D.counts()"
ab screenshot "$shots/知识库-选题条目-标过.png" >/dev/null 2>&1
at="$D.q('.kb-en .kb-idea-state')?.dataset.idea"
ab press ArrowDown >/dev/null
expect "按 ↓：还是原来排在它后面的那一条（防：标完它不在那张列表里了，上一条、下一条都按不动）" "$at === window.__was[2]"
ab press ArrowUp >/dev/null
expect "再按 ↑：跳过标掉的，回到它前面那一条" "$at === window.__was[0]"
no_page_errors "知识库：选题点到别处和它自己那一页"
fi

if section 3 日子过了的和几种空着; then
to_ideas 1440x900
ab eval "$D.roll()" >/dev/null
expect "日子过了的排在最后，写着「可能已过时」，题目浅一档（防：来不及写的排在前面，写完才发现过了）" \
  "(() => { $D.roll(); const n = $D.cards().length, at = (i) => $D.state(n + i);
     return ($D.keys().at(-1) === 'e4000000015' && [at(-3), at(-2), at(-1)].join() === '未写,未写 可能已过时,未写 可能已过时' \
       && $D.colour(n - 1) !== $D.colour(n - 3)) || [$D.keys(), at(-2), at(-1)].join(); })()"
ab screenshot "$shots/知识库-选题-日子过了.png" >/dev/null 2>&1

# 只看标了星的，再取消一颗
to_page '[data-kb-row=d0000000004]' '.kb-pi'
ab eval "$D.q('.kb-only-wide [aria-label=只看已标星]').click()" >/dev/null
expect "只看标了星的：这一种里标过的那几条（防：按了没变化）" "$D.keys().join() === 'e4000000004,e4000000013,e4000000022' || $D.keys().join()"
ab eval "$D.q('.row-button', $D.cards()[0]).click()" >/dev/null
expect "取消一颗：那条走了，右下角能撤销（防：手滑点掉一颗，那条就从眼前没了）" "($D.keys().length === 2 && $D.said() === '已取消星标') || $D.said()"
ab eval "$D.act().click()" >/dev/null
expect "「撤销」：回来了" "$D.keys()[0] === 'e4000000004'"
ab eval "$D.q('.kb-pi-open', $D.cards()[0]).click()" >/dev/null
at="$D.q('.kb-en .kb-idea-state')?.dataset.idea"
expect "（点开头一条）" "$at === 'e4000000004' && !document.querySelector('.kb-walk')"
ab press ArrowDown >/dev/null
expect "只看着标星的，按 ↓：到下一条标了星的（防：走到没标星的那几条里去了）" "$at === 'e4000000013' || $at"
ab eval "document.querySelector('.list-pane .tb [aria-label=取消星标]').click()" >/dev/null
expect "（这一条的星取消了）" "!!document.querySelector('.list-pane .tb [aria-label=标星]')"
ab press ArrowDown >/dev/null
expect "取消了这一条的星再按 ↓：从它原来的地方接着走（防：它不在里面了，按不动）" "$at === 'e4000000022' || $at"
check "到了最后一条标星的，「下一条」是灰的" "document.querySelector('.list-pane .tb [aria-label=下一条]').disabled"

# 窗口窄了：三种收进一颗按钮；底下的搜索框和提示条不叠
to_ideas 520x640
check "窄窗口：三种收进一颗按钮，星还在旁边（防：一整排把标题挤没了）" \
  "getComputedStyle($D.q('.kb-only-wide')).display === 'none' \
    && $D.all('.kb-only-narrow button').map((one) => one.getAttribute('aria-label')).join() === '只看：未写,只看已标星'"
ab eval "$D.button().click()" >/dev/null
expect "打开小面板" "!!$D.panel()"
ab screenshot "$shots/知识库-选题-小面板-520.png" >/dev/null 2>&1
check "窄窗口：小面板整个在窗口里" "(() => { const box = $D.panel().closest('.panel').getBoundingClientRect(); \
  return box.left >= 0 && box.right <= innerWidth && box.bottom <= innerHeight; })()"
ab eval "$D.choose('已过时')" >/dev/null
expect "窄窗口：提示条在底下的框上面，不压着它（防：两条叠在一起，都点不准）" \
  "(() => { const bar = $D.toast()?.getBoundingClientRect(), ask = document.querySelector('.askbar').getBoundingClientRect();
    return !!bar && bar.bottom < ask.top; })()"
ab eval "$D.q('.kb-only-narrow button').click()" >/dev/null
expect "点开是一张菜单" "$D.all('.menu:not([data-leaving]) [role^=menuitem]').length === 3"
ab eval "$D.all('.menu:not([data-leaving]) [role^=menuitem]').find((one) => one.textContent.includes('已过时')).click()" >/dev/null
expect "菜单里选「已过时」：只列这一种，按钮上写着（防：收进菜单以后选了没用）" \
  "$D.cards().length === 3 && $D.state().startsWith('已过时') && $D.q('.kb-only-narrow button').getAttribute('aria-label') === '只看：已过时'"

# 四条都没写：另外两种还空着
to_ideas 1440x900 '&kbentries=4'
ab eval "$D.show('已写')" >/dev/null
expect "一条已写的都没有：说清怎么标到这里来（防：空白一片，以为丢了）" "$D.q('.list-pane .empty-state')?.textContent.includes('将它的状态改为「已写」')"
ab screenshot "$shots/知识库-选题-没有已写的.png" >/dev/null 2>&1
ab eval "$D.show('未写')" >/dev/null
expect "切回「未写」：四条都在" "$D.cards().length > 1 && $D.counts() === '4 4'"
no_page_errors "知识库：选题日子过了的和几种空着"
fi
