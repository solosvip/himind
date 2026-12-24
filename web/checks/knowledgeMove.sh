# 网页检查：知识库主题页上挪和并（browserCheck.sh 拼进来跑，自己开页）。开页带 ?sources=all，几个来源的收藏都有。
# 主题移到别的分支、合并到别的主题、一句话移到别的主题、改一句话、换标记、添一段、标星：改了当场变，撤了和原来一样。
# 改名、改段落、删段落和没存成那几样在 knowledgeEdit.sh。每个 ✓ 后面写着它防什么问题。
source $here/lib/knowledgePages.zsh

items="[...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')]"
toast="((said) => [...document.querySelectorAll('.toast')].find((t) => t.textContent.includes(said))?.querySelector('button'))"
more="document.querySelector('.kb-pane .tb-right [aria-label=更多]')"
star="document.querySelector('.kb-pane .tb-right button')"
bar="document.querySelector('.kb-pane .tb').textContent"
name="document.querySelector('.tp-art h1')?.textContent"
picked="document.querySelector('.tp-say[data-on]')"
last_say="[...document.querySelectorAll('.tp-say')].at(-1)"
proof="document.querySelector('.tp-proof')?.textContent"
back="document.querySelector('.list-pane [data-act=back], .list-pane .tb button[aria-label^=返回]').click()"
# 菜单里写着 $1 的那一项
pick() {
  ab wait --fn "!!$items.find((m) => m.textContent.includes('$1'))" >/dev/null 2>&1 || true
  ab eval "$items.find((m) => m.textContent.includes('$1')).click()" >/dev/null
}
# 等换出来的那一份名单（里面没有 $1 了），点头一项
pick_first() {
  ab wait --fn "$items.length > 0 && !$items.some((m) => m.textContent.includes('$1'))" >/dev/null 2>&1 || true
  ab eval "window.__into = ${items}[0].textContent; ${items}[0].click()" >/dev/null
}
# 等写着 $1 的那条提示出来，点它上面的「撤回」
take_back() {
  ab wait --fn "!!$toast('$1')" >/dev/null 2>&1 || true
  ab eval "$toast('$1').click()" >/dev/null
}
# 更新记录里写着 $1 的那一回，点「撤回」
undo_turn() {
  ab wait --fn "[...document.querySelectorAll('.tp-history li')].some((li) => li.textContent.includes('$1'))" >/dev/null 2>&1 || true
  ab eval "[...document.querySelectorAll('.tp-history li')].find((li) => li.textContent.includes('$1')).querySelector('.tp-undo').click()" >/dev/null
}

to_kb
to_page .kt-trunk '.kt-limb .kt-row'
to_page '.kt-limb .kt-row:not([data-soft]):not(.kt-more)' .tp-proof
settle # 刚走进来：晚到的「改大小、滚动」落在刚开的菜单上会把它关掉
ab eval "window.__name = $name; window.__bar = $bar" >/dev/null

ab eval "$more.click()" >/dev/null
pick 移动到
pick 阳台种花
pick 浇水
expect "主题移到别的分支：上面的路径当场换过去（防：点了没反应）" "$bar.includes('浇水') && !window.__bar.includes('浇水')"
take_back 已移动到
expect "撤回移动：路径和原来一样（防：撤了还挂在新地方）" "$bar === window.__bar"

ab eval "$more.click()" >/dev/null
pick 合并到
pick_first 改名
expect "合并到别的主题：当场换到那一页，说一句合并到哪了（防：原地留着一页已经没有的主题）" "$name === window.__into && !!$toast('已合并到')"
take_back 已合并到
ab eval "$back" >/dev/null
ab wait --fn "!!document.querySelector('.kt-limb .kt-row') && !document.querySelector('.kb-walk')" >/dev/null 2>&1 || true
ab eval "[...document.querySelectorAll('.kt-limb .kt-row')].find((el) => el.textContent.includes(window.__name)).click()" >/dev/null
expect "撤回合并：原来那个主题又打得开，里面的话还在（防：撤了也找不回来）" \
  "$name === window.__name && document.querySelectorAll('.tp-say').length > 0"

ab wait --fn "!!document.querySelector('.tp-proof') && !document.querySelector('.kb-walk')" >/dev/null 2>&1 || true
settle
ab eval "$last_say.click()" >/dev/null
ab eval "window.__claim = $picked.dataset.claim; document.querySelector('.tp-proof .tp-claim-more').click()" >/dev/null
pick 移到别的主题
pick_first 改这句
gone="!document.querySelector('.tp-art [data-claim~=\"' + window.__claim + '\"]')"
expect "一句话移到别的主题：这一页上当场没了，说一句移到哪了（防：两边都有）" "$gone && !!$toast('已移到')"
take_back 已移到
expect "撤回：那一句回来了" "!($gone)"

ab eval "$last_say.click()" >/dev/null
ab eval "window.__proof = $proof; document.querySelector('.tp-proof .tp-claim-more').click()" >/dev/null
pick 改这句
ab wait --fn "!!document.querySelector('.tp-proof .tp-editor textarea')" >/dev/null 2>&1 || true
ab keyboard type "（补一句）" >/dev/null
ab press Meta+Enter >/dev/null
expect "改一句话存下：依据栏写着新的字和「已编辑」（防：打完回车字没变）" \
  "document.querySelector('.tp-proof .tp-why')?.textContent.includes('（补一句）') && document.querySelector('.tp-proof header').textContent.includes('已编辑')"
undo_turn 改了一句话
expect "更新记录里撤回这一回：依据栏和改之前一字不差（防：撤了字还在，或「已编辑」还挂着）" "$proof === window.__proof"

ab eval "window.__mark = $picked.dataset.mark; document.querySelector('.tp-proof .tp-pick').click()" >/dev/null
ab wait --fn "$items.some((m) => m.getAttribute('aria-checked') === 'false')" >/dev/null 2>&1 || true
ab eval "$items.find((m) => m.getAttribute('aria-checked') === 'false').click()" >/dev/null
expect "换一个标记：句子上的记号当场换（防：点了没反应）" "$picked.dataset.mark !== window.__mark"
undo_turn 改了一句的标记
expect "更新记录里撤回这一回：记号换回原来的" "$picked.dataset.mark === window.__mark"

ab eval "window.__count = document.querySelectorAll('.tp-part').length" >/dev/null
ab eval "document.querySelector('.tp-part').parentElement.querySelector('.tp-more').click()" >/dev/null
pick 下面添加
ab wait --fn "!!document.querySelector('.tp-editor textarea')" >/dev/null 2>&1 || true
ab keyboard type "手边这包豆子要多闷十秒。" >/dev/null
ab press Meta+Enter >/dev/null
expect "添一段：正文多出一段" "document.querySelectorAll('.tp-part').length === window.__count + 1"
undo_turn 添了一段
expect "更新记录里撤回这一回：添的那一段没了（防：添了撤不掉）" "document.querySelectorAll('.tp-part').length === window.__count"

ab eval "window.__star = $star.getAttribute('aria-pressed'); $star.click()" >/dev/null
expect "标星：星当场换样子" "$star.getAttribute('aria-pressed') !== window.__star"
ab eval "$star.click()" >/dev/null
expect "再点一下：和原来一样" "$star.getAttribute('aria-pressed') === window.__star"
no_page_errors "知识库：主题页上挪和并"
