# 网页检查：知识树上的名字能改（browserCheck.sh 拼进来跑，自己开页）。分支页工具栏的笔、侧栏、整棵树、分支页上的名字点右键。
# 主题页的改名在 knowledgeEdit.sh。每个 ✓ 后面写着它防什么问题。
source $here/lib/knowledgePages.zsh

pen="document.querySelector('.kb-pane .tb-right [aria-label=改名]')"
field="document.querySelector('.panel:not([data-leaving]) .name-panel input')"
big="document.querySelector('.kt-limb-name')?.textContent"
bar="document.querySelector('.kb-pane .tb').textContent"
row="((name) => [...document.querySelectorAll('.sb-tree .sb-cat')].find((r) => r.querySelector('.nav-row-label').textContent === name))"
press_button="((name) => [...document.querySelectorAll('.name-panel button')].find((b) => b.textContent.trim() === name).click())"
back="[...document.querySelectorAll('.toast:not([data-leaving]) button')].findLast((b) => b.textContent === '撤回')"
renames="window.__fakeShell.sent.filter((m) => m.path === '/v1/knowledge/change').length"

# 在写着 $2 的那一样（$1 是选择器）上点右键，点「改名」，等框出来
right_rename() {
  ab eval "(() => { const el = [...document.querySelectorAll('$1')].find((el) => el.textContent.includes('$2')), r = el.getBoundingClientRect();
    el.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: r.left + r.width / 2, clientY: r.top + 6 })); })()" >/dev/null
  ab wait --fn "!!document.querySelector('.menu:not([data-leaving]) [role^=menuitem]')" >/dev/null 2>&1 || true
  ab eval "[...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')].find((m) => m.textContent.includes('改名')).click()" >/dev/null
  ab wait --fn "$field === document.activeElement" >/dev/null 2>&1 || true
}

to_kb
to_page .kt-trunk '.kt-limb .kt-row'
ab eval "$pen.click()" >/dev/null
expect "分支页点那支笔：出来一个框，原来的名字选好了（防：模型起错的名字没地方改；要先删一遍旧名字）" \
  "(() => { const f = $field; return f === document.activeElement && f.value === '咖啡' && f.selectionStart === 0 && f.selectionEnd === 2; })()"
ab keyboard type "咖啡与茶" >/dev/null
ab press Enter >/dev/null
expect "回车就存：大名字、上面的路径、侧栏那一行一起换（防：改了一处，别处还是旧的）" \
  "$big === '咖啡与茶' && $bar.includes('咖啡与茶') && !!$row('咖啡与茶') && !$row('咖啡')"
expect "说一句改成了什么，能撤回" "document.querySelector('.toast').textContent.includes('已改名为「咖啡与茶」') && !!$back"
ab eval "$back.click()" >/dev/null
expect "撤回：三处都换回来（防：改错了退不回去）" "$big === '咖啡' && $bar.includes('咖啡') && !$bar.includes('咖啡与茶') && !!$row('咖啡')"

ab eval "window.__renames = $renames; $pen.click()" >/dev/null
ab wait --fn "$field === document.activeElement" >/dev/null 2>&1 || true
ab press Backspace >/dev/null
check "名字删空了：「保存」点不了（防：存出一个没名字的分支）" "[...document.querySelectorAll('.name-panel button')].at(-1).disabled"
ab keyboard type "不要的名字" >/dev/null
ab press Escape >/dev/null
expect "（框收掉了）" "!document.querySelector('.name-panel')"
check "Esc 不改：没有发出去（防：按了取消还是改了）" "$renames === window.__renames && $big === '咖啡'"

ab eval "$pen.click()" >/dev/null
ab wait --fn "$field === document.activeElement" >/dev/null 2>&1 || true
ab eval "window.__fakeShell.online = false" >/dev/null
ab keyboard type "没存成的名字" >/dev/null
ab eval "$press_button('保存')" >/dev/null
expect "后台没开：说一句没存成，框还开着、字还在（防：打的字没了，还以为改好了）" \
  "[...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('未能保存')) && $field.value === '没存成的名字' && $big === '咖啡'"
ab eval "window.__fakeShell.online = true" >/dev/null
ab eval "$press_button('保存')" >/dev/null
expect "后台开了再点一下：存上了" "$big === '没存成的名字' && !document.querySelector('.panel:not([data-leaving])')"

# 真点一下底下的空处
away() { ab mouse move 900 860 >/dev/null; ab mouse down >/dev/null; ab mouse up >/dev/null; }
again="[...document.querySelectorAll('.toast:not([data-leaving]) button')].find((b) => b.textContent === '接着改')"
ab eval "$pen.click()" >/dev/null
ab wait --fn "$field === document.activeElement" >/dev/null 2>&1 || true
ab keyboard type "点开就存" >/dev/null
away
expect "打完字点别处：存上了（防：点一下别的地方，改的名字没了）" "$big === '点开就存' && !document.querySelector('.panel:not([data-leaving])')"
ab eval "$pen.click()" >/dev/null
ab wait --fn "$field === document.activeElement" >/dev/null 2>&1 || true
ab keyboard type "没存成的名字" >/dev/null
ab eval "window.__fakeShell.online = false" >/dev/null
away
expect "点别处时后台没开：说一句没存成，能接着改" "$big === '点开就存' && !!$again"
ab eval "window.__fakeShell.online = true; $again.click()" >/dev/null
expect "点「接着改」：框又开了，刚才打的字还在（防：没存成，字也没了）" "$field?.value === '没存成的名字'"
ab eval "$press_button('保存')" >/dev/null
expect "再存：存上了" "$big === '没存成的名字'"

right_rename '.kt-limb .kt-group' 冲煮
ab keyboard type "怎么冲" >/dev/null
ab press Enter >/dev/null
expect "分支页上一组的名字点右键改：当场换" "[...document.querySelectorAll('.kt-group')].some((g) => g.textContent.includes('怎么冲'))"

right_rename '.sb-tree .sb-cat' 骑车
ab keyboard type "自行车" >/dev/null
ab press Enter >/dev/null
expect "侧栏的主干点右键改：那一行换了，人还在原来那一页（防：右键当成点了，跳走）" "!!$row('自行车') && $big === '没存成的名字'"
check "侧栏选中那一行的数字靠右，和上面几行的数字对齐（防：能展开的行，数字挤在名字后面）" \
  "(() => { const right = (el) => Math.round(el.getBoundingClientRect().right);
    return right($row('没存成的名字').querySelector('.nav-row-count')) === right(document.querySelector('[data-kb-row=tree] .nav-row-count')); })()"

to_page '[data-kb-row=tree]' '.kt-name'
expect "整棵树上也是新名字" "['自行车', '怎么冲'].every((name) => [...document.querySelectorAll('.kt-trunk, .kt-name')].some((t) => t.textContent === name))"
right_rename '.kt-trunk' 做饭
ab keyboard type "下厨" >/dev/null
ab eval "$press_button('保存')" >/dev/null
expect "整棵树上的名字点右键改：树上当场换" "[...document.querySelectorAll('.kt-trunk')].some((t) => t.textContent === '下厨')"

# 按 ⌘Z 一步步往回撤，最近改的先撤
trunks="[...document.querySelectorAll('.kt-trunk')].map((t) => t.textContent)"
latest="[...document.querySelectorAll('.toast:not([data-leaving])')].at(-1)"
ab press Meta+z >/dev/null
expect "⌘Z：撤最近改的那一回，说一声撤了什么（防：提示条走了就再也撤不了）" \
  "$trunks.includes('做饭') && !$trunks.includes('下厨') && $latest?.textContent.includes('已撤销：改名为「下厨」')"
ab press Meta+z >/dev/null
expect "再按一下：撤再前面那一回，在别的页上改的也撤得了" "$trunks.includes('骑车') && $latest?.textContent.includes('已撤销：改名为「自行车」')"
right_rename '.kt-trunk' 做饭
ab keyboard type "下厨" >/dev/null
ab press Enter >/dev/null
expect "（又改了一回）" "$trunks.includes('下厨') && !!$back"
ab eval "$back.click()" >/dev/null
expect "（提示条上撤回了）" "$trunks.includes('做饭')"
ab press Meta+z >/dev/null
expect "提示条上撤过的，⌘Z 不再撤它，接着撤更早的（防：同一回撤两遍，说已经撤回了）" \
  "$latest?.textContent.includes('已撤销：改名为「怎么冲」') && [...document.querySelectorAll('.kt-name')].some((t) => t.textContent === '冲煮')"
