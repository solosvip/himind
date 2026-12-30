# 网页检查：知识库主题页改一段的框（browserCheck.sh 拼进来跑，自己开页）：一行一格，加黑、清单、表都照页上的样子排，不露 MD 的记号。
# 拿样样齐全的那一页试（&kbpage=whole）：第 2 段有加黑的半句、六栏的表、四行「名字：说明」。哪种写法怎么拆、怎么拼回去在 sheet/*.test.ts。
source $here/lib/knowledgePages.zsh

cells="[...document.querySelectorAll('.tp-editor textarea')]"
cell="((said) => $cells.find((one) => one.value.startsWith(said)))"
said="((look) => [...document.querySelectorAll('.tp-editor [data-look=' + look + '] textarea')].map((one) => one.value).join('/'))"
part="document.querySelectorAll('.tp-part')[1]"
# 光标在哪：那一格的字，光标处写一道 ▏
at="((one) => one.value?.slice(0, one.selectionStart) + '▏' + one.value?.slice(one.selectionStart))(document.activeElement)"
changes="window.__fakeShell.sent.filter((one) => one.path === '/v1/knowledge/change').map((one) => JSON.parse(one.body))"
# 光标放到以 $1 开头的那一格的第 $2 个字前面（不写就是末尾）
into() { ab eval "(() => { const one = $cell('$1'), at = ${2:-one.value.length}; one.focus(); one.setSelectionRange(at, at); })()" >/dev/null; }
# 打开第 2 段的框
edit() {
  ab eval "$part.parentElement.querySelector('.tp-more').click()" >/dev/null
  ab wait --fn "!!document.querySelector('.menu:not([data-leaving]) [role^=menuitem]')" >/dev/null 2>&1 || true
  ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')].find((one) => one.textContent === '编辑').click()" >/dev/null
  ab wait --fn "$cells.length > 0" >/dev/null 2>&1 || true
}
# 有哪几格的字没露全：框的高照底下垫的那份字算，两份折的行得一样
cut="$cells.filter((one) => one.scrollHeight - one.clientHeight > 1 || one.scrollWidth - one.clientWidth > 1).map((one) => one.value).join('；')"

to_kb '&kbpage=whole'
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-art
ab eval "window.__was = $part.innerText" >/dev/null
edit
expect "改一段：加黑的半句、表、清单一格一格，星号、竖线、减号一个不露，每格的字都露全（防：对着 **、|、- 改，删错一个就乱了）" \
  "(!$cells.some((one) => /\\*\\*|\\||\\[\\^|^- /.test(one.value)) && $cells.length > 20 && !$cut && ${cells}[0].value === '一个人喝，买小号就够〔1〕。')
    || $cells.map((one) => one.value).join(' ')"
expect "六栏的表：每格前面写着是哪一栏（防：折着排以后不知道 120 克说的是什么）" \
  "(() => { const names = [...document.querySelectorAll('.tp-sh-row')].find((row) => row.textContent !== undefined && row.querySelector('.tp-sh-named'));
    return [...names.querySelectorAll('.tp-sh-named')].map((one) => [...one.querySelectorAll('textarea')].map((field) => field.value).join('：')).join('，'); })()
    === '型号：小号〔2〕，一次最多：240 毫升，滴完：2 分钟，适合谁：一个人喝，或者想多试几种豆子，重量：120 克，价钱：60 元'"
[[ -z ${HIMIND_KN_SHOTS-} ]] || ab screenshot "$HIMIND_KN_SHOTS/改一段-表.png" >/dev/null 2>&1

into 照样能用
ab press Enter >/dev/null
ab keyboard type "新滤杯" >/dev/null
ab press Enter >/dev/null
ab keyboard type "先冲一遍再用" >/dev/null
expect "在最后一条按回车：下面添一条，回车去下一格，打的字落在新的一条里（防：要自己打减号、星号、冒号）" "$said('list').endsWith('照样能用，换一张厚一点的滤纸就行/新滤杯/先冲一遍再用')"
into 照样能用 5
ab press Meta+z >/dev/null
expect "⌘Z 退掉刚打的那几个字（防：按了退掉别的收藏上的事，字还在）" "$said('list').endsWith('/新滤杯/') && !document.querySelector('.toast')"
ab eval "window.__fakeShell.command('undo')" >/dev/null
ab eval "window.__fakeShell.command('undo')" >/dev/null
expect "菜单栏的「撤销」也是退这个框里的：多添的那一条也退掉了" "$said('list').endsWith('/旧滤杯/照样能用，换一张厚一点的滤纸就行')"
ab press Meta+Shift+z >/dev/null
ab press Meta+Shift+z >/dev/null
ab press Meta+Shift+z >/dev/null
expect "⇧⌘Z 一步步放回来，光标停在放回来的字后面" "$said('list').endsWith('/新滤杯/先冲一遍再用') && $at === '先冲一遍再用▏'"

into 再大的冲不满 7
ab press Enter >/dev/null
expect "一句话中间按回车：断成两段，光标在下一段开头" "${cells}[1].value === '再大的冲不满，' && $at === '▏水走得太快，反而容易酸。'"
ab press Backspace >/dev/null
expect "在开头按删除：接回上一段，一个字不少，光标停在接上的地方" "$at === '再大的冲不满，▏水走得太快，反而容易酸。' && document.activeElement === ${cells}[1]"

ab eval "$cell('大号').closest('.tp-sh-row').querySelector('.tp-sh-drop').click()" >/dev/null
into 滴完
ab keyboard type "要多久" >/dev/null
expect "删掉表里一行，改一处栏名：那一行没了，每一行前面的栏名一起换（防：要一行行改）" \
  "!$cell('大号') && $cells.filter((one) => one.value === '滴完要多久').length === 2 && !$cells.some((one) => one.value === '滴完')"
ab press Meta+Enter >/dev/null
expect "存下来：页上那张表少一行、栏名换了，横条还在，清单多一条，没动过的一个字没变（防：改一格，整段排的样子变了）" \
  "(() => { const page = $part, rows = page.querySelectorAll('.tp-table .tp-tr:not(.tp-th)'), pairs = [...page.querySelectorAll('.tp-pairs li')];
    return !document.querySelector('.tp-editor') && rows.length === 2 && !!rows[0].querySelector('.tp-meter i')
      && page.querySelector('.tp-th').textContent.includes('滴完要多久')
      && pairs.length === 5 && pairs[4].textContent.replace(/\\s/g, '') === '新滤杯先冲一遍再用' && page.innerText.startsWith(window.__was.slice(0, 30)); })()"
expect "发出去的还是标准 MD：没动过的几行和原来一样，新的一条照同样的写法" \
  "(() => { const text = $changes.at(-1)?.text ?? '';
    return text.includes('一次最多（横条，满 1000 毫升）') && text.includes('| **中号**[^') && text.endsWith('\\n- **新滤杯**：先冲一遍再用'); })()"

edit
ab eval "window.__sent = $changes.length" >/dev/null
into 平底
ab press ArrowDown >/dev/null
expect "上下键在几条之间走，停在同一栏" "document.activeElement.value === '滤纸'"
ab press Meta+Enter >/dev/null
expect "什么都没改就存：框收掉，不发出去（防：更新记录里多一句没变化的话）" "!document.querySelector('.tp-editor') && $changes.length === window.__sent"

for size in 760x900 520x700; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  edit
  expect "窄窗口（$size）：每格的字露全，不往右顶出去（防：一窄就切字）" \
    "(!$cut && document.querySelector('.tp-sh').scrollWidth <= document.querySelector('.tp-sh').clientWidth) || $cut || '顶出去了'"
  [[ -z ${HIMIND_KN_SHOTS-} ]] || ab screenshot "$HIMIND_KN_SHOTS/改一段-$size.png" >/dev/null 2>&1
  ab press Escape >/dev/null
  expect "（$size）Esc 收掉" "!document.querySelector('.tp-editor')"
done
ab set viewport 1440 900 >/dev/null
no_page_errors "知识库：主题页改一段的框"
