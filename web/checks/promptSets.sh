# 网页检查：「提示词」里的合集（browserCheck.sh 拼进来跑，提示词第 07 张；用 browserCheck.sh 的 open_shell、$S）：一条收藏里给了一长串的，收成一格。
# 1 图片：只占一格，点开在原地摊开、再收起，里面照样展开、换条，两个一起摊开，离开再回来；2 找和改：搜到里面的一条、去它的合集、整个移走再撤销、
# 废纸篓里的、来了新的、少了一条；3 视频：合集那一格、里面的排得齐、全没画面的；4 文字：指着看目录、目录里直接复制、点开、点一条、上下键、收起。
# 编的合集每类一个，二十四条（setSamples.ts，?sets=24）。每个 ✓ 后面写着它防什么问题。
P=window.__pp
G=window.__fakeShell.prompts
sets_page() {
  open_shell "$1"
  ab eval "$S.holdToasts(); localStorage.removeItem('himind.prompts.notice'); \
    Object.assign(window.__fakeShell.ai.uses, { promptGather: 'm00000001', quickDecide: 'm00000001' }); \
    $(cat $here/promptWallHelpers.js $here/promptTextsHelpers.js $here/promptEditsHelpers.js $here/promptSetsHelpers.js)" >/dev/null
  expect "侧栏「提示词」点进去（检查自己的准备）" "$S.detail() === 'none' && !!$P.words() || ($P.go(), false)"
  ab eval "$P.kind('$2')" >/dev/null
  expect "到了这一类，画好了（检查自己的准备）" "$P.still() && !!$S.\$('.prompt-wall [data-bundle], .prompt-names [data-bundle]')"
}
spread() {
  ab eval "$P.setOf('$1').click()" >/dev/null
  expect "摊开「$1」（检查自己的准备）" "$P.still() && $P.trayNames().includes('$1') || $P.trayNames()"
}

if section 1 图片; then
ab set viewport 2082 1229 >/dev/null
sets_page "?prompts=26&sets=24" image
expect "给了二十四条的一篇只占一格，写着名字和几条；工具栏上数的还是提示词（防：一篇把整面墙占满）" \
  "$P.sets().length === 1 && $P.sets()[0].textContent === '二十四节气的画：一天一份提示词24条' && $P.cells().every((one) => $P.idOf(one) < 500000) \
    && $P.words() === '图片50 视频24 前端 文字24' && $P.sets()[0].querySelectorAll('img').length > 7 || JSON.stringify([$P.sets()[0].textContent, $P.words()])"
ab eval "window.__places = $P.places(); window.__top = $P.area().scrollTop" >/dev/null
spread 二十四节气
expect "点它：在它那一排正下面摊开，名字那一行看得见，别的让开，谁也不压着谁（防：摊在几屏以外，像没反应）" \
  "$P.sits() === true && $P.topSeen() === true && $P.kidsOf().length > 5 && $P.sets()[0].getAttribute('aria-expanded') === 'true' \
    || JSON.stringify([$P.sits(), $P.topSeen()])"
ab eval "$P.sets()[0].dispatchEvent(new MouseEvent('click', { bubbles: true, detail: 2 }))" >/dev/null; sleep 0.2
expect "连着点两下的第二下不算（防：摊开了又马上收起来）" "$P.still() && $P.trays().length === 1"
ab eval "$P.sets()[0].click()" >/dev/null
expect "再点收起：墙和原来一模一样，停在原来的地方（防：收起以后页面跳走）" \
  "$P.still() && !$P.trays().length && $P.places() === window.__places && $P.area().scrollTop === window.__top || String($P.area().scrollTop)"

spread 二十四节气
ab eval "$P.open($P.idAt('image', 2))" >/dev/null
expect "里面的一条照样展开，开在它那一排下面" "$P.still() && $P.title() === '惊蛰：远处一声闷雷' && $P.parted() === true || String($P.title())"
ab eval "$P.press('ArrowRight')" >/dev/null
expect "→：换到里面的下一条" "$P.still() && $P.title() === '春分：日影落在院子正中' && $P.parted() === true || String($P.title())"
ab eval "$P.press('Escape')" >/dev/null
expect "Esc：先收这一条，合集还摊开着（防：按一下退了两层）" "$P.still() && !$P.panel() && $P.trays().length === 1"
ab eval "$P.press('Escape')" >/dev/null
expect "再按 Esc：收起合集，那一格在眼前" \
  "$P.still() && !$P.trays().length && $P.box($P.sets()[0]).y >= 70 && $P.box($P.sets()[0]).bottom <= innerHeight || String($P.trays().length)"

ab eval "$P.addTwin('image')" >/dev/null
expect "另一篇也收成一格（检查自己的准备）" "$P.still() && $P.sets().length === 2 && $P.words().startsWith('图片62 ')"
spread 二十四节气
spread 另一篇
expect "两个都摊开：刚点的那个紧挨着那一排，另一个接在它下面，不叠着（防：点了第二个，它摊在几屏以外）" \
  "$P.trayNames() === '另一篇里的十二条,二十四节气的画：一天一份提示词' && $P.sits(0) === true && $P.topSeen(0) === true || JSON.stringify([$P.trayNames(), $P.sits(0)])"
ab eval "$S.\$('.sb-nav [data-kb]').click()" >/dev/null
expect "去了知识库（检查自己的准备）" "!$S.\$('.prompt-pane')"
ab eval "$P.go()" >/dev/null
expect "离开再回来：两个都还摊开着（防：看一眼别的，又要重新点开）" "$P.still() && $P.trays().length === 2 && $P.sits(0) === true || $P.trayNames()"
ab eval "$P.kind('video')" >/dev/null
expect "换到视频（检查自己的准备）" "$P.still() && !!$S.\$('.prompt-wall [aria-label=视频提示词]')"
ab eval "$P.kind('image')" >/dev/null
expect "换一类再换回来：都收好了" "$P.still() && $P.sets().length === 2 && !$P.trays().length"
no_page_errors "提示词合集：图片"
ab set viewport 1000 700 >/dev/null
sets_page "?prompts=3&sets=24" image
expect "窗口不大、墙上没几张，合集那一格矮：名字和条数写成一行，上下都露全（防：照两行写，字只露半截）" \
  "innerWidth === 1000 && $P.box($P.sets()[0]).h < 108 && $P.wordsWhole($P.sets()[0]) === true || $P.wordsWhole($P.sets()[0])"
no_page_errors "提示词合集：矮的那一格"
fi

if section 2 找和改; then
ab set viewport 1440 900 >/dev/null
sets_page "?prompts=26&sets=24" image
ab eval "$P.seek('茶园')" >/dev/null
expect "搜的时候不收着：搜到哪条露哪条，名字后面写着它出自哪个合集（防：搜到了，却要自己去合集里翻）" \
  "$P.still() && $P.cells().map($P.idOf).join() === String($P.idAt('image', 5)) && !$P.sets().length \
    && $P.cells()[0].textContent.includes('谷雨：茶园起了雾二十四节气的画') || $P.cells().map((one) => one.textContent).join()"
ab eval "$P.open($P.idAt('image', 5))" >/dev/null
expect "点开就是它，出处那一行也写着合集" "$P.still() && $P.title() === '谷雨：茶园起了雾' && $P.homeName().textContent === '二十四节气的画：一天一份提示词'"
ab eval "$P.homeName().click()" >/dev/null
expect "点合集的名字：搜的字放开，合集在眼前摊开着" \
  "$P.still() && $S.\$('.prompt-find input').value === '' && $P.sits() === true && $P.topSeen() === true && !$P.panel() || $P.trayNames()"

ab eval "window.__at = Math.round($P.box($S.\$('.prompt-tray h3')).y); $G.put($P.pictured(), { phase: 'done', made: 2 })" >/dev/null
expect "正摊开着，最前面来了两条新的：它在眼前一动不动（防：正看着，忽然被挤下去）" \
  "$P.still() && $P.words().startsWith('图片52 ') && Math.round($P.box($S.\$('.prompt-tray h3')).y) === window.__at && $P.sits() === true \
    || JSON.stringify([window.__at, $P.box($S.\$('.prompt-tray h3')).y, $P.sits()])"
ab eval "$P.drop($P.idAt('image', 1))" >/dev/null
expect "里面少了一条：还摊开着，写着二十三条（防：少一条就认不出，自己收了起来）" \
  "$P.still() && $P.trays().length === 1 && $P.sets()[0].textContent.endsWith('23条') && $P.sits() === true || $P.trayNames()"

ab eval "$P.trayButton('更多').click()" >/dev/null
expect "合集的「更多」：能收起、去看原收藏、整个重新整理、整个移走" "$P.items().join() === '收起合集,打开原收藏,重新整理,移到废纸篓' || $P.items().join()"
ab eval "$P.pick('移到废纸篓')" >/dev/null
expect "整个移到废纸篓：先收起来再拿走，说清移走了几条" \
  "$P.still() && !$P.sets().length && $P.said().endsWith('的 23 条提示词移到废纸篓') && $P.words().startsWith('图片28 ') || JSON.stringify([$P.said(), $P.words()])"
ab eval "$P.row('trash').click()" >/dev/null
expect "废纸篓里一条条摆着，不收成一格（防：放回一条，要先点开合集）" "$P.still() && !$P.sets().length && $P.cells().length > 5 && $P.words().startsWith('图片23')"
ab eval "$P.open($P.idAt('image', 5))" >/dev/null
expect "点开一条，写着它出自哪个合集；合集不在这儿，名字点不了" \
  "$P.still() && $P.homeName().textContent === '二十四节气的画：一天一份提示词' && $P.homeName().tagName === 'SPAN' || $P.homeName().outerHTML"
ab eval "$P.row('image').click()" >/dev/null
expect "回到图片（检查自己的准备）" "$P.still() && !$S.\$('.prompt-bin') && $P.words().startsWith('图片28 ')"
ab eval "$P.tapToast('撤销')" >/dev/null
expect "撤销一回，二十三条全回来（防：要撤二十三回）" "$P.still() && $P.sets().length === 1 && $P.words().startsWith('图片51 ') || $P.words()"
no_page_errors "提示词合集：找和改"
fi

if section 3 视频; then
ab set viewport 1440 900 >/dev/null
sets_page "?prompts=0&films=14&sets=24" video
expect "视频那面墙上也只占一格，和别的格子一样大：小画面放不下的写还有几条，底下写着名字和几条" \
  "$P.sets().length === 1 && $P.sets()[0].textContent.endsWith('+16二十四节气，每个拍十秒合集 · 24 条') && $P.words() === '图片24 视频38 前端 文字24' \
    && ['w', 'h'].every((side) => $P.box($P.sets()[0])[side] === $P.box($P.cells()[0])[side]) || JSON.stringify([$P.sets()[0].textContent, $P.words()])"
spread 二十四节气
expect "点开：摊在它那一排下面，里面的和外面一样大（防：里外两种排法）" \
  "$P.sits(0, 28) === true && $P.topSeen() === true && $P.sameWide() === true || JSON.stringify([$P.sits(0, 28), $P.topSeen(), $P.sameWide()])"
ab eval "$P.trayButton('收起').focus(); document.activeElement.click()" >/dev/null
expect "点右上角的「收起」也行，焦点回到那一格（防：接着按键盘，不知道停在哪）" \
  "$P.still() && !$P.trays().length && document.activeElement === $P.sets()[0] || document.activeElement.outerHTML.slice(0, 80)"
ab eval "$P.strip('video')" >/dev/null
expect "全没有画面了：小格子里写题目（检查自己的准备）" "$P.still() && !$P.sets()[0].querySelector('img') && $P.sets()[0].textContent.startsWith('立春：冰面裂开第一道缝')"
spread 二十四节气
expect "全没画面的照样排，格子里写着提示词的开头（防：一片空格子）" \
  "$P.sameWide() === true && $P.sits(0, 28) === true && $P.kidsOf().every((one) => one.querySelector('.prompt-shot-words')?.textContent.length > 4) \
    || JSON.stringify([$P.sameWide(), $P.sits(0, 28)])"
no_page_errors "提示词合集：视频"
fi

if section 4 文字; then
ab set viewport 1440 900 >/dev/null
sets_page "?prompts=0&texts=14&sets=24" text
expect "左边一列里只占一行，写着几条" "$P.bundleRow().textContent === '二十四封节气来信，每封都有写法24' && !$P.kidNames() && $P.names().length === 14 || $P.bundleRow().textContent"
ab eval "$P.pointRow()" >/dev/null
expect "指着它，右边是里面的目录：二十四条各叫什么、做什么" \
  "$P.onRow() === true && $P.picks().length === 24 && $P.picks()[17].textContent.includes('霜降那天写的信') || JSON.stringify([$P.onRow(), $P.picks().length])"
at=$(ab eval "$P.pickSpot(2)"); at=${at//\"/}
ab mouse move ${=at} >/dev/null
expect "指着目录里的一条：右头出「复制」，别的几条没有" "$P.pickReady() === '3' || $P.pickReady()"
at=$(ab eval "$P.pickSpot(2, true)"); at=${at//\"/}
ab mouse move ${=at} >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null
expect "点它：复制的是这一条的全文，写着已复制；还看着目录，合集没摊开（防：要先点进去，才复制得了）" \
  "$S.sentLast('copy')?.text === $P.list().find((one) => one.id === $P.idAt('text', 2)).text && $P.pickSaid() === '3' && $P.onRow() === true && !$P.kidNames() \
    || JSON.stringify([$S.sentLast('copy'), $P.pickSaid(), $P.onRow()])"
ab eval "window.__sent = $S.sentLast('copy'); window.__y = Math.round($P.box($P.bundleRow()).y); $P.bundleRow().click()" >/dev/null
expect "点它：在它下面摊开，它自己不动；不当成复制（防：点开合集，剪贴板里的字没了）" \
  "$P.still() && $P.kidNames() === 24 && Math.round($P.box($P.bundleRow()).y) === window.__y && $S.sentLast('copy') === window.__sent \
    || JSON.stringify([$P.kidNames(), window.__y])"
ab eval "$P.picks()[17].click()" >/dev/null
expect "点目录里的第十八条：读它，左边滚到看得见" "$P.still() && $P.reading() === '霜降那天写的信' && $P.shown() === true || JSON.stringify([$P.reading(), $P.shown()])"
ab eval "$P.press('ArrowDown')" >/dev/null
expect "↓：接着读里面的下一条" "$P.still() && $P.reading() === '立冬那天写的信' && $P.shown() === true || $P.reading()"
ab eval "$P.press('Escape')" >/dev/null
expect "Esc：收起，停在合集那一行上，看得见它（防：收起以后不知道读到哪了）" \
  "$P.still() && !$P.kidNames() && $P.onRow() === true && $P.box($P.bundleRow()).y >= 70 && $P.box($P.bundleRow()).bottom <= innerHeight || $P.onRow()"
ab eval "$P.press('ArrowDown')" >/dev/null
expect "再按 ↓：到合集后面的那条，不钻进收着的里面" "$P.still() && $P.reading() === $P.names()[2].textContent || JSON.stringify([$P.reading(), $P.names()[2].textContent])"
ab eval "$P.bundleRow().click()" >/dev/null
expect "再摊开（检查自己的准备）" "$P.still() && $P.kidNames() === 24 && $P.onRow() === true"
ab eval "$P.press('Escape'); $P.press('ArrowDown')" >/dev/null
expect "一按 Esc 就按 ↓：收起，读它后面那条（防：正收着又钻回里面，合集自己又摊开）" \
  "$P.still() && !$P.kidNames() && $P.reading() === $P.names()[2].textContent || JSON.stringify([$P.kidNames(), $P.reading()])"

ab eval "$P.seek('谷雨')" >/dev/null
expect "搜到里面的一条：读着它，出处写着合集" "$P.still() && $P.reading() === '谷雨那天写的信' && $P.homeName().textContent === '二十四封节气来信，每封都有写法' || $P.reading()"
ab eval "$P.homeName().click()" >/dev/null
expect "点合集的名字：搜的字放开，合集摊开着，还读着这一条" \
  "$P.still() && $S.\$('.prompt-find input').value === '' && $P.kidNames() === 24 && $P.reading() === '谷雨那天写的信' && $P.shown() === true || $P.reading()"
no_page_errors "提示词合集：文字"
fi
