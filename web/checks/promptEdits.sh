# 网页检查：「提示词」里能改的几样（browserCheck.sh 拼进来跑，提示词第 06、13 张；用 browserCheck.sh 的 open_shell、$S）。
# 1 菜单：右键、「更多」是同一份，复制、标星、在访达中显示、重命名、重新整理、打开原收藏，选着字点右键留给系统；2 换分类：换一组、去看它、新建并移入、重名、归到视频；
# 3 侧栏的分类：新建、改名、删掉里面的归到「其他」；4 废纸篓：拿走、撤销、里面能做的、放回、彻底删除、清空；
# 5 换图：小面板里有哪几张、摆在哪，点一张、连着点、键盘走、没换成，空着的补上，视频那一类。
# 改动都记在假后台里（fakePromptEdits.ts），撤销走的是应用里的那一份。每个 ✓ 后面写着它防什么问题。
P=window.__pp
G=window.__fakeShell.prompts
it=window.__id
edits_page() {
  open_shell "$1"
  # 提示条先不自己走：后面要点它上面的按钮，电脑一慢就赶不上
  ab eval "$S.holdToasts(); localStorage.removeItem('himind.prompts.notice'); \
    Object.assign(window.__fakeShell.ai.uses, { promptGather: 'm00000001', quickDecide: 'm00000001' }); \
    $(cat $here/promptWallHelpers.js $here/promptEditsHelpers.js)" >/dev/null
  expect "侧栏「提示词」点进去（检查自己的准备）" "$S.detail() === 'none' && !!$P.words() || ($P.go(), false)"
  expect "墙画好了（检查自己的准备）" "$P.still() && $P.cells().length > 5"
}
# 点菜单里的一项，等它出来再点
pick() {
  expect "菜单里有「$1」（检查自己的准备）" "$P.items().includes('$1') || $P.items().join()"
  ab eval "$P.pick('$1')" >/dev/null
}
# 墙上那一条点右键，点「移到」底下的 $1
move_to() {
  ab eval "$P.rightOn($it)" >/dev/null
  pick 移到
  pick "$1"
}

if section 1 菜单; then
ab set viewport 1440 900 >/dev/null
edits_page "?prompts=60&texts=14"
ab eval "$it = $P.find((one) => !one.foreign && !one.starred); $P.rightOn($it)" >/dev/null
expect "墙上点右键：能做的都在，删除在最后；这一格圈着（防：墙上几十张，不知道要改的是哪张）" \
  "$P.items().join() === '复制提示词,标星,重命名,移到,更换图片,打开原收藏,在访达中显示,重新整理,移到废纸篓' && $P.drawn($it).hasAttribute('data-context') || $P.items().join()"
ab eval "$P.pick('复制提示词')" >/dev/null
expect "从菜单里复制：说一声已复制（防：菜单一收，不知道复制上没有）" "$P.copied() === $P.one($it).text && $P.said() === '已复制'"
ab eval "$P.rightOn($it)" >/dev/null
pick 在访达中显示
expect "在访达中显示的就是这一条" "$G.revealed.join() === String($it)"
ab eval "$P.rightOn($it)" >/dev/null
pick 标星
expect "标星：看得见，不另说" "$P.one($it).starred && $P.said() === '已复制' || $P.said()"

ab eval "$P.rightOn($it)" >/dev/null
expect "再点右键：那一项换成「取消标星」" "$P.items()[1] === '取消标星' || $P.items().join()"
ab eval "$P.pick('重命名')" >/dev/null
expect "重命名：小面板贴着那一格，原来的题目选好了（防：要先删一遍旧题目）" \
  "$P.field() === document.activeElement && $P.field().value === $P.one($it).title && $P.field().selectionEnd === $P.field().value.length \
    && $P.beside($P.drawn($it)) === true || String($P.sheet() && $P.beside($P.drawn($it)))"
ab keyboard type "窗台上的纸船" >/dev/null
ab press Enter >/dev/null
expect "回车就存：墙上当场换了题目，不另说" \
  "!$P.sheet() && $P.one($it).title === '窗台上的纸船' && $P.drawn($it).querySelector('[data-face]').getAttribute('aria-label') === '展开「窗台上的纸船」' \
    && $P.said() === '已复制'"

ab eval "$P.open($it)" >/dev/null
expect "展开着的也是新题目" "$P.still() && $P.title() === '窗台上的纸船' || String($P.title())"
ab eval "$P.act('更多').click()" >/dev/null
expect "右上角「更多」和右键是同一份" "$P.items().length === 9 && $P.items()[8] === '移到废纸篓' || $P.items().join()"
ab eval "$P.pick('重命名')" >/dev/null
expect "面板贴着「更多」，不压在题目上（防：正要改的题目被盖住）" \
  "$P.field() === document.activeElement && $P.beside($P.act('更多')) === true || String($P.sheet() && $P.beside($P.act('更多')))"
ab press Backspace >/dev/null
expect "题目删空了：「保存」点不了" "$P.save().disabled"
ab keyboard type "不要的题目" >/dev/null
ab press Escape >/dev/null
expect "Esc：只收面板，没改，展开着的还开着（防：按一下退了两层）" "!$P.sheet() && !!$P.panel() && $P.title() === '窗台上的纸船'"

ab eval "$P.kind('text')" >/dev/null
expect "到了文字这一类（检查自己的准备）" "$P.still() && !!$P.cell(400000)"
ab eval "$P.open(400000)" >/dev/null
expect "展开头一条（检查自己的准备）" "$P.still() && $P.title() === $P.one(400000).title"
ab eval "getSelection().selectAllChildren($P.inside('.prompt-text')); window.__ours = $P.rightText()" >/dev/null
expect "全文里选了几个字，在上面点右键：留给系统的「拷贝」（防：想拷一句，拷不了）" "window.__ours === false && !$P.items().length"
ab eval "window.__ours = (getSelection().removeAllRanges(), $P.rightText())" >/dev/null
expect "没选字：出这一条的菜单" "window.__ours === true && $P.items()[0] === '复制提示词' || $P.items().join()"
ab eval "$it = 400000; $pace.hold('prompts'); $P.pick('重新整理')" >/dev/null
expect "重新整理：说一声，叫后台整理的是它原来那条收藏，废纸篓里的不拿回来" \
  "$P.said() === '正在重新整理提示词' && $P.gathered() === JSON.stringify({ id: $P.one($it).item }) || $P.gathered()"
ab eval "$P.rightText()" >/dev/null
pick 打开原收藏
expect "打开原收藏：到那一条，开着它" "!$S.\$('.prompt-pane') && $S.detail() !== 'none'"
no_page_errors "改提示词：菜单"
fi

if section 2 换分类; then
ab set viewport 1440 900 >/dev/null
edits_page "?prompts=60&films=14"
ab eval "$it = $P.idOf($P.cells()[1]); window.__n = $P.count('食物')" >/dev/null
ab eval "$P.rightOn($it)" >/dev/null
pick 移到
expect "「移到」：列着这一类的分类，现在在哪个打着勾；别的几类写着会进哪个" \
  "$P.checked() !== '' && $P.items().includes('新建分类') && $P.menu().at(-1).textContent.startsWith('文字提示词') || $P.items().join()"
ab eval "$P.pick('食物')" >/dev/null
expect "放进「食物」：当场离开「最近」去那一组，能过去看（防：放进去了，点开那个分类却没有它）" \
  "$P.still() && $P.shelves()[0] === '最近5' && $P.count('食物') === window.__n + 1 && $P.said() === '已移到「食物」' && $P.offers() === '撤销,查看' \
    || JSON.stringify([$P.shelves(), $P.said(), $P.offers()])"
ab eval "$P.tapToast('查看')" >/dev/null
expect "「查看」：滑到那一组，展开着它" "$P.still() && $P.title() === $P.one($it).title && $P.lit() === $P.scope('食物').dataset.promptScope || String($P.lit())"
ab eval "$P.press('KeyZ', { metaKey: true })" >/dev/null
expect "⌘Z：回到「最近」，还展开着它" "$P.still() && $P.count('最近') === 6 && $P.count('食物') === window.__n && $P.title() === $P.one($it).title"
ab eval "$P.press('Escape')" >/dev/null
expect "收起来（检查自己的准备）" "$P.still() && !$P.panel() && !!$P.drawn($it)"

move_to 新建分类
expect "新建分类的面板贴着那一格" "$P.field() === document.activeElement && $P.beside($P.drawn($it)) === true || String($P.sheet() && $P.beside($P.drawn($it)))"
ab keyboard type "食物" >/dev/null
ab press Enter >/dev/null
expect "重名：说为什么，面板和打的字都在" "$P.said() === '新建失败：已有名为「食物」的分类' && $P.field()?.value === '食物' || $P.said()"
ab mouse move 1100 160 >/dev/null
ab mouse down >/dev/null; ab mouse up >/dev/null
expect "点别处：面板收了，提示条上能接着改（防：打的字没了）" "!$P.sheet() && $P.offers() === '接着改' || $P.offers()"
expect "那一下落在一张图上：只收面板，没把它点开（防：收个面板，墙整个动了）" \
  "!!document.elementFromPoint(1100, 160).closest('[data-cell]') && $P.still() && !$P.panel() || String($P.title())"
ab eval "$P.tapToast('接着改')" >/dev/null
expect "「接着改」：打的字还在，已经选好" "$P.field() === document.activeElement && $P.field().value === '食物'"
ab keyboard type "夜景" >/dev/null
ab press Enter >/dev/null
expect "建好了，也放进去了；侧栏当场多一行" "$P.still() && $P.count('夜景') === 1 && $P.said() === '已移到新分类「夜景」' && $P.shelves().at(-1) === '夜景1' || $P.said()"
expect "拿走的是眼前头一条：墙还停在「最近」（防：整面墙跟着它跑到最底下的新分类去）" "$P.still() && $P.lit() === 'image/recent' || $P.lit()"
ab eval "$P.press('KeyZ', { metaKey: true })" >/dev/null
expect "⌘Z 一回：退出来，刚建的分类也没了（防：留下一个空分类）" "$P.still() && !$P.scope('夜景') && $P.count('最近') === 6"

move_to 视频提示词
expect "归到视频：这面墙上没有它了，工具栏上的数跟着变" \
  "$P.still() && !$P.drawn($it) && $P.words() === '图片59 视频15 前端 文字' && $P.said().startsWith('已移到「视频 › ') || JSON.stringify([$P.words(), $P.said()])"
ab eval "$P.tapToast('查看')" >/dev/null
expect "「查看」：换到视频，展开着它" "$P.still() && $P.title() === $P.one($it).title && $P.lit() === 'video' || String($P.lit())"
no_page_errors "改提示词：换分类"
fi

if section 3 侧栏的分类; then
ab set viewport 1440 900 >/dev/null
edits_page "?prompts=60&films=30"
expect "「＋」只在正看着的这一类上；「最近」不是分类，改不了" "!!$P.more('图片') && !$P.more('视频') && !$P.more('最近') && !!$P.more('食物')"
ab eval "$P.more('图片').click()" >/dev/null
expect "点「＋」：在列表里开一行写名字" "$P.naming() === document.activeElement"
ab keyboard type "字体" >/dev/null
ab press Enter >/dev/null
expect "建好了：滑到那一组，空着的写「暂无提示词」（防：建完不知道建在哪，看着像坏了）" \
  "$P.still() && $P.lit() === $P.scope('字体')?.dataset.promptScope && $P.shelves().at(-1) === '字体暂无提示词' || JSON.stringify([$P.lit(), $P.shelves()])"
ab eval "$P.right($P.scope('字体'))" >/dev/null
expect "分类上点右键" "$P.items().join() === '重命名,删除分类' || $P.items().join()"
ab eval "$P.pick('重命名')" >/dev/null
expect "那一行变成输入框，原来的名字在里面" "$P.naming() === document.activeElement && $P.naming().value === '字体'"
ab keyboard type "字体与排版" >/dev/null
ab press Enter >/dev/null
expect "侧栏、墙上的标题一起换" "!!$P.scope('字体与排版') && $P.shelves().at(-1) === '字体与排版暂无提示词' || $P.shelves().join()"

ab eval "window.__n = $P.count('食物'); $P.more('食物').click()" >/dev/null
pick 删除分类
expect "删掉一个分类：里面的归到「其他」，说有几条（防：以为跟着一起删了）" \
  "$P.still() && !$P.scope('食物') && $P.count('其他') === window.__n && /^已删除分类「食物」，其中 \\d+ 条移到「其他」\$/.test($P.said()) \
    || JSON.stringify([$P.count('其他'), window.__n, $P.said()])"
expect "「其他」改不了名、删不掉" "!$P.more('其他')"
ab eval "$P.tapToast('撤销')" >/dev/null
expect "撤销：分类回来，里面的也都回来" "$P.still() && $P.count('食物') === window.__n && !$P.scope('其他')"
no_page_errors "改提示词：侧栏的分类"
fi

if section 4 废纸篓; then
ab set viewport 1440 900 >/dev/null
edits_page "?prompts=60&texts=14"
# 挑一条带能改的地方的
ab eval "$it = $P.find((one) => one.slots?.length); $P.open($it)" >/dev/null
expect "展开一条（检查自己的准备）" "$P.still() && !!$P.slots()"
ab eval "$P.press('Backspace', { metaKey: true })" >/dev/null
expect "⌘⌫：收起来、拿走，说一声，能撤销" \
  "$P.still() && !$P.panel() && !$P.drawn($it) && $P.binned() === String($it) && $P.said().endsWith('移到废纸篓') && $P.offers() === '撤销' || $P.said()"
ab eval "$P.press('KeyZ', { metaKey: true })" >/dev/null
expect "⌘Z：回到原处，还展开着它（防：手滑按错一下，正看的那条得重新找）" "$P.still() && !$P.binned() && $P.title() === $P.one($it).title"
ab eval "$P.act('更多').click()" >/dev/null
pick 移到废纸篓
expect "从「更多」里也一样（检查自己的准备）" "$P.still() && $P.binned() === String($it)"

ab eval "window.__y = $P.rowTop('废纸篓'); $P.scope('废纸篓').click()" >/dev/null
expect "点侧栏的废纸篓：只看里面的，工具栏上写着各有几条；点的那一行还在原处（防：上面的分类一收，那一行从鼠标底下跑了）" \
  "$P.still() && $P.words() === '图片1 视频 前端 文字' && $P.cells().length === 1 && $P.lit() === 'trash' && $P.rowTop('废纸篓') === window.__y \
    || JSON.stringify([$P.words(), $P.lit(), $P.rowTop('废纸篓'), window.__y])"
expect "里面不分组，只有搜索，没有只看标星、模型两颗" \
  "!$P.shelves().length && !$P.tool('只看标星') && !$S.\$('.prompt-model') && $S.\$('.prompt-find input').placeholder === '搜索废纸篓'"
ab eval "$P.open($it)" >/dev/null
expect "展开：能复制、放回、彻底删除；没有标星，能改的地方是普通的字（防：在废纸篓里填了半天，白填）" \
  "$P.still() && ['复制提示词', '放回', '彻底删除'].every((label) => !!$P.act(label)) && !$P.act('标星') && !$P.act('填写') && !$P.slots()"
ab eval "$P.act('放回').click()" >/dev/null
expect "放回：说一声；里面空了" "$P.still() && !$P.binned() && $P.said().endsWith('从废纸篓放回') && $P.empty() === '废纸篓为空' || JSON.stringify([$P.said(), $P.empty()])"
ab eval "$P.scope('图片').click()" >/dev/null
expect "回到外面：它在墙上原来的地方" "$P.still() && $P.words() === '图片60 视频 前端 文字14' && $P.idOf($P.cells().find((one) => one.contains($P.drawn($it)))) === $it"

ab eval "$P.toBin($P.list().filter((one) => one.kind === 'text').slice(0, 2))" >/dev/null
expect "侧栏写着里面有两条（检查自己的准备）" "$P.count('废纸篓') === 2"
ab eval "$P.scope('废纸篓').click()" >/dev/null
expect "图片在里面一条都没有、文字有：直接看文字的（防：进去一看是空的，以为没删）" \
  "$P.still() && $S.\$('.prompt-kinds [aria-selected=true]').dataset.kind === 'text' && $S.\$\$('.prompt-wall .prompt-note').length === 2"
ab eval "$P.kind('video')" >/dev/null
expect "换到没有的那一类：说别的类里有几条" "$P.empty() === '废纸篓中没有视频提示词「文字」中有 2 条。' || $P.empty()"
ab eval "$P.kind('text')" >/dev/null
expect "再换回来（检查自己的准备）" "$P.still() && !!$P.cell(400000)"
ab eval "$P.open(400000)" >/dev/null
expect "展开一条（检查自己的准备）" "$P.still() && !!$P.button('彻底删除')"
ab eval "window.__two = $P.binned(); $P.button('彻底删除').click()" >/dev/null
expect "彻底删除先问，写着找不回来、原收藏不受影响" "$P.asks().includes('无法恢复') && $P.asks().includes('原收藏不受影响') || $P.asks()"
ab eval "$P.answer('取消')" >/dev/null
expect "取消：一条没少" "!$P.asks() && $P.binned() === window.__two && !!$P.button('彻底删除')"
ab eval "$P.button('彻底删除').click()" >/dev/null
expect "再问（检查自己的准备）" "!!$P.asks()"
ab eval "$P.answer('彻底删除')" >/dev/null
expect "确认：没有了，展开着的那块收起来，只剩另一条" \
  "$P.still() && $P.binned() === window.__two.split(',')[1] && !$P.panel() && $S.\$\$('.prompt-wall .prompt-note').length === 1 || $P.binned()"
ab eval "$P.button('清空').click()" >/dev/null
expect "清空也先问，写着几条" "$P.asks().includes('1 条') || $P.asks()"
ab eval "$P.answer('清空废纸篓')" >/dev/null
expect "清空：里面空了，那一句也没了" "$P.still() && !$P.binned() && $P.empty() === '废纸篓为空' && !$P.binLine()"
no_page_errors "改提示词：废纸篓"
fi

if section 5 换图; then
ab set viewport 1650 964 >/dev/null
edits_page "?prompts=60&films=14"
ab eval "$it = $P.idOf($P.cells()[0]); $pace.hold('/v1/prompts/pictures'); $P.rightOn($it)" >/dev/null
pick 更换图片
expect "后台还在看图：小面板先开着，写着在读什么（防：点了没反应，又点一回）" "$P.swapSays() === '正在读取原文中的图片' && !$P.choices().length || $P.swapSays()"
ab eval "window.__at = $P.swapAt().slice(0, 2).join(); $pace.release('/v1/prompts/pictures')" >/dev/null
expect "图到了：拼图切开的每一格、整张、单独的几张都在，现在用着的圈着，焦点也在它上面" \
  "$P.choices().map($P.called).join() === '第 1 张图的第 1 格,第 1 张图的第 2 格,第 1 张图的第 3 格,第 1 张图的第 4 格,第 1 张图的第 5 格,第 1 张图的第 6 格,第 1 张图，整张,第 2 张图,第 3 张图' \
    && $P.ringed() === '第 2 张图' && document.activeElement === $P.choice('第 2 张图') && $P.swapSays() === '另有 2 张未下载' \
    || JSON.stringify([$P.choices().map($P.called), $P.ringed(), $P.swapSays()])"
expect "小面板没挪地方，也没盖住要换的那一格（防：图一到，面板从右边跳到下面；换成了什么看不见）" \
  "$P.swapAt().slice(0, 2).join() === window.__at && $P.apart($P.drawn($it)) === true || JSON.stringify([window.__at, $P.swapAt(), $P.apart($P.drawn($it))])"
expect "拼图里的一格：只露它自己那一块，铺满了（防：格子里露着旁边那张的边）" "$P.cropped(2) === true || String($P.cropped(2))"
ab eval "$pace.hold('/v1/prompts/pictures'); $P.choice('第 1 张图的第 3 格').click()" >/dev/null
expect "点一格：圈马上过去，不等后台" "$P.ringed() === '第 1 张图的第 3 格' && !!$P.swapping() || $P.ringed()"
ab eval "$P.choice('第 3 张图').click()" >/dev/null
expect "没换完又点一张：圈跟着走（检查自己的准备）" "$P.ringed() === '第 3 张图' || $P.ringed()"
ab eval "$pace.release('/v1/prompts/pictures')" >/dev/null
expect "照后点的换上：小面板自己收，墙上画着它，不另说，那一格不再圈着" \
  "$P.still() && !$P.swapping() && $P.wears($it, 8) === true && !$P.said() && !$S.\$('[data-context]') || JSON.stringify([$P.wears($it, 8), $P.said()])"
ab eval "$P.press('KeyZ', { metaKey: true })" >/dev/null
expect "⌘Z：退到先点的那一格，说撤的是什么（防：两张一起退了，或者退到没见过的一张）" \
  "$P.still() && $P.wears($it, 2) === true && $P.said() === '已撤销：更换图片「' + $P.one($it).title + '」' || JSON.stringify([$P.wears($it, 2), $P.said()])"

ab eval "$P.rightOn($it)" >/dev/null
pick 更换图片
expect "再打开：圈着现在用的那一格，焦点就在它上面（防：要从头一张一张按过去）" "$P.ringed() === '第 1 张图的第 3 格' && document.activeElement === $P.choice('第 1 张图的第 3 格') || $P.ringed()"
ab press ArrowRight >/dev/null
expect "→：到下一格，还没换" \
  "document.activeElement === $P.choice('第 1 张图的第 4 格') && $P.ringed() === '第 1 张图的第 3 格' || document.activeElement.getAttribute('aria-label')"
ab press Enter >/dev/null
expect "回车：换上它" "$P.still() && !$P.swapping() && $P.wears($it, 3) === true || String($P.wears($it, 3))"

ab eval "$P.rightOn($it)" >/dev/null
pick 更换图片
expect "打开着（检查自己的准备）" "$P.ringed() === '第 1 张图的第 4 格'"
ab eval "window.__pictures = $G.pictures; $G.pictures = () => ({ choices: [] }); $P.choice('第 2 张图').click()" >/dev/null
expect "没换成：圈退回原来那张，说为什么，小面板还开着（防：以为换上了）" \
  "$P.ringed() === '第 1 张图的第 4 格' && $P.said().startsWith('更换图片失败：') && $P.wears($it, 3, window.__pictures) === true \
    || JSON.stringify([$P.ringed(), $P.said()])"
ab press Escape >/dev/null
ab eval "$P.rightOn($it)" >/dev/null
pick 更换图片
expect "原文里一张都没有：只写这一句" "$P.swapSays() === '原文中没有图片' && !$P.choices().length || $P.swapSays()"
ab press Escape >/dev/null

ab eval "$G.pictures = window.__pictures; $G.change([$it], (was) => was.map((one) => (one.id === $it ? { ...one, media: [] } : one)))" >/dev/null
expect "一条没有配图的（检查自己的准备）" "$P.still() && !$P.swapping() && !!$P.paper($P.cell($it))"
ab eval "$P.open($it)" >/dev/null
expect "展开着，只有字（检查自己的准备）" "$P.still() && !!$P.panel() && !$P.inside('.prompt-big')"
ab eval "$P.act('更多').click()" >/dev/null
pick 添加图片
expect "空着的叫「添加图片」：小面板贴着「更多」，没有哪张圈着" "$P.choices().length === 9 && !$P.ringed() || JSON.stringify([$P.choices().length, $P.ringed()])"
ab eval "$P.choice('第 1 张图的第 2 格').click()" >/dev/null
expect "补上了：展开着的那块当场有了画面，底下能看整张拼图，还开着（防：补完得收起来重新点开才看得到）" \
  "$P.still() && !!$P.panel() && !!$P.inside('.prompt-big img') && $P.inside('.prompt-thumbs').children.length === 2 \
    && $P.showing($P.one($it).media[0]) && $P.parted() === true || JSON.stringify([!!$P.panel(), $P.inside('.prompt-thumbs')?.children.length, $P.parted()])"
ab eval "$P.press('Escape')" >/dev/null
expect "收起来：墙上那一格也是它" "$P.still() && !$P.panel() && $P.wears($it, 1) === true || String($P.wears($it, 1))"

ab eval "$P.kind('video')" >/dev/null
expect "到了视频这一类（检查自己的准备）" "$P.still() && !!$S.\$('.prompt-film')"
ab eval "$it = $P.idOf($P.cells()[0]); $P.rightOn($it)" >/dev/null
pick 更换视频
expect "视频那一类：图和视频都能换，哪张是视频写着" \
  "$P.ringed() === '第 1 段视频' && $P.choices().filter((one) => one.textContent === '视频').length === 2 && $P.swapSays() === '另有 2 个文件未下载' \
    || JSON.stringify([$P.ringed(), $P.swapSays()])"
ab press Escape >/dev/null
ab eval "$S.sampleClip().then((src) => { $G.pictures = () => ({ choices: [{ url: 'https://example.com/bare.mp4', film: true, bare: true, src, \
  width: 320, height: 180, media: [{ role: 'video', url: 'https://example.com/bare.mp4', src }] }] }); $P.rightOn($it); return true; })" >/dev/null
pick 更换视频
expect "视频没有封面：格子里画它自己开头那一帧（防：只读到头就停，在 himind 的窗口里是一格空白）" \
  "(() => { const film = $P.choices()[0]?.querySelector('video'); return film?.readyState > 1 && film.currentTime === 0.1 \
    || JSON.stringify([film?.readyState, film?.currentTime]); })()"
ab press Escape >/dev/null
ab eval "$G.pictures = window.__pictures; $G.change([$it], (was) => was.map(({ item, ...one }) => (one.id === $it ? one : { item, ...one })))" >/dev/null
expect "原收藏没有了（检查自己的准备）" "$P.still() && !$P.swapping() && $P.one($it).item === undefined"
ab eval "$P.rightOn($it)" >/dev/null
expect "原收藏彻底删了的：这一项点不了，写着为什么" \
  "$P.menu().some((one) => one.disabled && one.textContent === '更换视频原收藏已删除') || $P.menu().map((one) => one.textContent).join()"
no_page_errors "改提示词：换图"
fi
