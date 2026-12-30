# 网页检查：知识库主题页上改内容（接在 knowledgeTopic.sh 后面跑，用它的 open_topic）。改了马上变、撤得回来、没存成说一句。
menu_item="((text) => [...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')].find((m) => m.textContent.includes(text)).click())"
items="[...document.querySelectorAll('.menu:not([data-leaving]) [role^=menuitem]')]"
pick() {
  ab wait --fn "!!$items.find((m) => m.textContent.includes('$1'))" >/dev/null 2>&1 || true
  ab eval "$menu_item('$1')" >/dev/null
}
title="document.querySelector('.tp-art h1')"
part="document.querySelector('.tp-part')"

ab set viewport 1440 900 >/dev/null
open_topic
ab eval "window.__name = $title.textContent; window.__star = document.querySelector('.kb-pane .tb-right button').getAttribute('aria-pressed')" >/dev/null
ab eval "document.querySelector('.kb-pane .tb-right button').click()" >/dev/null
expect "主题页：点星标，星当场换样子（防：点了没反应）" \
  "document.querySelector('.kb-pane .tb-right button').getAttribute('aria-pressed') !== window.__star"

ab eval "document.querySelector('.kb-pane .tb-right [aria-label=更多]').click()" >/dev/null
pick 改名
expect "改名：题目原地变成框，原来的名字选好了（防：要先删一遍旧名字）" \
  "(() => { const f = document.querySelector('.tp-title-input'); return !!f && f === document.activeElement && f.selectionEnd === f.value.length; })()"
ab keyboard type "闷蒸要多久" >/dev/null
ab press Enter >/dev/null
expect "改名：回车就存，题目换成新名字、写着「已编辑」，更新记录多一条" \
  "$title?.textContent === '闷蒸要多久' && document.querySelector('.tp-twig').textContent.includes('已编辑')
   && document.querySelector('.tp-history li').textContent.includes('改名')"
ab eval "document.querySelector('.tp-history .tp-undo').click()" >/dev/null
expect "更新记录里撤回这一回：题目换回原来的（防：改错了退不回去）" "$title.textContent === window.__name && !document.querySelector('.tp-twig').textContent.includes('已编辑')"

ab eval "window.__said = $part.querySelectorAll('.tp-mkb').length; $part.parentElement.querySelector('.tp-more').click()" >/dev/null
pick 编辑
expect "编辑一段：原地变成框，出处记号写成〔1〕（防：把 [^s…] 这种东西露给人看）" \
  "(() => { const said = [...document.querySelectorAll('.tp-editor textarea')].map((f) => f.value).join();
    return said.includes('〔1〕') && !said.includes('[^'); })()"
ab keyboard type "这是我补的一句。" >/dev/null
ab press Meta+Enter >/dev/null
expect "编辑一段：⌘回车存，新字在、写着「已编辑」、原来几处标记一个不少（防：改一个字，出处全丢了）" \
  "$part.textContent.includes('这是我补的一句') && $part.querySelector('.tp-tag')?.textContent.includes('已编辑')
   && $part.querySelectorAll('.tp-mkb').length === window.__said"
ab eval "$part.parentElement.querySelector('.tp-more').click()" >/dev/null
pick 恢复
expect "恢复为 AI 写的内容：补的那句没了、「已编辑」没了" "!$part.textContent.includes('这是我补的一句') && !$part.querySelector('.tp-tag')"

# 框开了就一直开着，直到存或取消
typed="[...document.querySelectorAll('.tp-editor')].map((one) => [...one.querySelectorAll('textarea')].at(-1).value.slice(-6)).join()"
edit_nth() {
  ab eval "document.querySelectorAll('.tp-part')[$1].parentElement.querySelector('.tp-more').click()" >/dev/null
  pick 编辑
  ab wait --fn "document.querySelectorAll('.tp-editor').length === $1 + 1" >/dev/null 2>&1 || true
}
ab eval "window.__two = [...document.querySelectorAll('.tp-part')].slice(0, 2).map((one) => one.textContent).join()" >/dev/null
edit_nth 0
ab keyboard type "先改了一半" >/dev/null
edit_nth 1
ab keyboard type "再改第二处" >/dev/null
expect "改着一段，又去改另一段：两处都开着，先前打的字还在（防：没存的那段悄悄没了）" "$typed === '。先改了一半,。再改第二处'"
ab eval "document.querySelector('[data-kb-row=waiting]').click()" >/dev/null
expect "（到别的页去了）" "!!document.querySelector('.kb-wts') && !document.querySelector('.tp-art')"
ab eval "$S.navKey('back')" >/dev/null
expect "换一页再回来：打了一半的字都在，光标不自己跳进去（防：去翻一眼别的，回来白写了）" \
  "$typed === '。先改了一半,。再改第二处' && !document.activeElement.closest('.tp-editor')"
ab eval "[...document.querySelectorAll('.tp-editor')].forEach((one) =>
  [...one.querySelectorAll('button')].find((b) => b.textContent === '取消').click())" >/dev/null
expect "都点「取消」：两段还是原来的字" "!$typed && [...document.querySelectorAll('.tp-part')].slice(0, 2).map((one) => one.textContent).join() === window.__two"

ab eval "window.__count = document.querySelectorAll('.tp-part').length; $part.parentElement.querySelector('.tp-more').click()" >/dev/null
pick 下面添加
ab wait --fn "!!document.querySelector('.tp-editor textarea')" >/dev/null 2>&1 || true
ab keyboard type "手边这包豆子要多闷十秒。" >/dev/null
ab press Meta+Enter >/dev/null
expect "在下面添一段：新的一段紧跟在这一段后面，不是排到最后（防：添在哪和看到的不一样）" \
  "document.querySelectorAll('.tp-part').length === window.__count + 1 && document.querySelectorAll('.tp-part')[1].textContent.includes('多闷十秒')"
ab eval "document.querySelectorAll('.tp-part')[1].parentElement.querySelector('.tp-more').click()" >/dev/null
pick 删除
expect "删掉一段：当场没了，提示里能撤回" \
  "document.querySelectorAll('.tp-part').length === window.__count && [...document.querySelectorAll('.toast button')].some((b) => b.textContent === '撤回')"
ab eval "[...document.querySelectorAll('.toast button')].find((b) => b.textContent === '撤回').click()" >/dev/null
expect "撤回删除：那一段回来了" "document.querySelectorAll('.tp-part').length === window.__count + 1"

ab eval "[...document.querySelectorAll('.tp-say')].at(-1).click()" >/dev/null
ab eval "document.querySelector('.tp-proof .tp-pick').click()" >/dev/null
pick 有争议
expect "换一句的标记：依据栏、句子、题目下面那排数一起换（防：三处对不上）" \
  "document.querySelector('.tp-proof header b').textContent === '有争议' && !!document.querySelector('.tp-say[data-on][data-mark=disputed]')
   && document.querySelector('.tp-proof header').textContent.includes('已编辑')"
ab eval "document.querySelector('.tp-proof .tp-claim-more').click()" >/dev/null
pick 改这句
ab wait --fn "!!document.querySelector('.tp-proof .tp-editor textarea')" >/dev/null 2>&1 || true
sleep 0.4
ab screenshot "$shots/知识库-主题页-改一句.png" >/dev/null 2>&1
ab press Escape >/dev/null
expect "改一句话时按 Esc：框收掉，什么都没改" "!document.querySelector('.tp-editor')"

ab eval "window.__sent = window.__fakeShell.sent.length; document.querySelector('.tp-proof .tp-pick').click()" >/dev/null
pick 有争议
sleep 0.4
check "换标记时点的就是现在这个：不发出去（防：更新记录里多一句没变化的话）" \
  "window.__fakeShell.sent.slice(window.__sent).every((m) => m.path !== '/v1/knowledge/change')"
ab eval "document.querySelector('.tp-proof .tp-pick').click()" >/dev/null
pick 观点
ab wait --fn "!!document.querySelector('.tp-say[data-on][data-mark=opinion]')" >/dev/null 2>&1 || true
expect "标记和类别都是「观点」的那一句：依据栏最上面只写一遍" "document.querySelector('.tp-proof header').textContent.split('观点').length === 2"

ab eval "$part.parentElement.querySelector('.tp-more').click()" >/dev/null
pick 编辑
ab wait --fn "!!document.querySelector('.tp-editor textarea')" >/dev/null 2>&1 || true
ab eval "window.__was = window.__fakeShell.rewriteTopic()" >/dev/null
sleep 0.4
ab keyboard type "改到一半时后台重写了。" >/dev/null
ab press Meta+Enter >/dev/null
expect "改到一半后台把这一段重写了：存回去的记号还是点「编辑」时那几处（防：〔1〕接到别的说法上，看不出来）" \
  "(() => { const sent = window.__fakeShell.sent.filter((m) => m.path === '/v1/knowledge/change').map((m) => JSON.parse(m.body))
    .filter((b) => b.op === 'edit' && b.field === 'text').at(-1);
   const marks = (s) => (s.match(/\\[\\^[^\\]]+\\]/g) ?? []).join();
   return sent.text.includes('后台重写了') && marks(window.__was[sent.id]) !== '' && marks(sent.text) === marks(window.__was[sent.id]); })()"
ab eval "document.querySelector('.kb-pane .tb-right [aria-label=更多]').click()" >/dev/null
pick 改名
ab wait --fn "!!document.querySelector('.tp-title-input')" >/dev/null 2>&1 || true
ab eval "window.__mine = $part.textContent; window.__fakeShell.rewriteTopic()" >/dev/null
sleep 0.4
ab press Enter >/dev/null
expect "改名框开着时后台改了名：没动字就回车，不把后台的新名字盖回去" "!document.querySelector('.tp-title-input') && $title.textContent.endsWith('（后台改过）')"
expect "后台又重写了一遍：我改过的那一段一个字没变、还写着「已编辑」，AI 写的那几段换成了新的（防：AI 把人写的盖掉）" \
  "$part.textContent === window.__mine && $part.querySelector('.tp-tag')?.textContent.includes('已编辑')
   && [...document.querySelectorAll('.tp-part')].some((one) => one.textContent.includes('重写了第 2 遍'))"

ab eval "window.__fakeShell.online = false; window.__name = $title.textContent; document.querySelector('.kb-pane .tb-right [aria-label=更多]').click()" >/dev/null
pick 改名
ab wait --fn "!!document.querySelector('.tp-title-input')" >/dev/null 2>&1 || true
ab keyboard type "断网时改的名字" >/dev/null
ab press Enter >/dev/null
expect "没存成：说一句，题目还是原来的，打的字能接着改（防：字看着改了、其实没存）" \
  "$title?.textContent === window.__name && [...document.querySelectorAll('.toast')].some((t) => t.textContent.includes('未能保存') && !!t.querySelector('button'))"
ab eval "window.__fakeShell.online = true; [...document.querySelectorAll('.toast button')].find((b) => b.textContent === '接着改').click()" >/dev/null
expect "点「接着改」：框回来，里面是刚才打的字" "document.querySelector('.tp-title-input')?.value === '断网时改的名字'"
ab press Escape >/dev/null

ab eval "$part.parentElement.querySelector('.tp-more').focus()" >/dev/null
sleep 0.4
ab screenshot "$shots/知识库-主题页-段落按钮.png" >/dev/null 2>&1
ab eval "$part.parentElement.querySelector('.tp-more').click()" >/dev/null
sleep 0.4
ab screenshot "$shots/知识库-主题页-段落菜单.png" >/dev/null 2>&1
ab eval "window.__top = $part.querySelector('p').getBoundingClientRect().top" >/dev/null
pick 编辑
ab wait --fn "!!document.querySelector('.tp-editor textarea')" >/dev/null 2>&1 || true
expect "改一段时字不挪地方：框里第一行和原来那一行同高（防：一点编辑整段往下跳、叶子对不齐）" \
  "Math.abs($part.querySelector('textarea').getBoundingClientRect().top - window.__top) <= 1"
sleep 0.4
ab screenshot "$shots/知识库-主题页-改一段.png" >/dev/null 2>&1
ab press Escape >/dev/null
ab eval "document.querySelector('.kb-pane .tb-right [aria-label=更多]').click()" >/dev/null
sleep 0.4
ab screenshot "$shots/知识库-主题页-更多菜单.png" >/dev/null 2>&1

# 上次没更新成的：写为什么，点「重试」排到最前面写
trouble="document.querySelector('.tp-trouble')"
ab eval "$pace.hold('extract'); window.__fakeShell.failTopic('正文未通过核对，稍后自动重试')" >/dev/null
expect "没更新成：写为什么，后面一颗「重试」（防：只说没成，只能干等它自己再来）" \
  "$trouble?.textContent === '上次更新未完成：正文未通过核对，稍后自动重试重试' && !!$trouble.querySelector('button:enabled')"
ab screenshot "$shots/知识库-主题页-没更新成.png" >/dev/null 2>&1
ab eval "window.__tall = $trouble.offsetHeight; $trouble.querySelector('button').click()" >/dev/null
expect "点「重试」：换成等着写，下面的字不跳（防：点了没反应、不知道收下没有）" "$trouble?.textContent === '等待更新正文' && $trouble.offsetHeight === window.__tall"
ab eval "$pace.release('extract')" >/dev/null
expect "写好了：这一行自己没了（防：写好了还说没成）" "!!$title && !$trouble"

# 窗口不够高时编辑框开在底下那一条上面。.tp-dock 是按存入顺序看的那一条
above_dock="document.querySelector('.tp-editor-foot').getBoundingClientRect().bottom <= document.querySelector('.tp-dock').getBoundingClientRect().top"
for size in 1100x700 520x400; do
  ab set viewport ${size%x*} ${size#*x} >/dev/null
  open_topic
  ab eval "$part.parentElement.querySelector('.tp-more').click()" >/dev/null
  pick 编辑
  ab wait --fn "!!document.querySelector('.tp-editor textarea')" >/dev/null 2>&1 || true
  expect "改一段（$size）：「取消」「保存」整排在底下那一条上面（防：按钮躲在它后面，点不着）" "$above_dock"
  sleep 0.4
  ab screenshot "$shots/知识库-主题页-改一段-$size.png" >/dev/null 2>&1
  ab press Escape >/dev/null
  ab eval "[...document.querySelectorAll('.tp-say')].at(-1).click()" >/dev/null
  # 人是看着按钮点的：先把它滚到中间
  ab eval "document.querySelector('.tp-proof .tp-claim-more').scrollIntoView({ block: 'center' })" >/dev/null
  sleep 0.4
  ab eval "document.querySelector('.tp-proof .tp-claim-more').click()" >/dev/null
  pick 改这句
  ab wait --fn "!!document.querySelector('.tp-proof .tp-editor textarea')" >/dev/null 2>&1 || true
  expect "改一句（$size）：按钮也在它上面" "$above_dock"
  sleep 0.4
  ab screenshot "$shots/知识库-主题页-改一句-$size.png" >/dev/null 2>&1
  ab press Escape >/dev/null
done
ab set viewport 1440 900 >/dev/null

# 连着改两回名，撤回前一回
open_topic
for name in 闷蒸要多久 闷三十秒就够; do
  ab eval "document.querySelector('.kb-pane .tb-right [aria-label=更多]').click()" >/dev/null
  pick 改名
  ab wait --fn "!!document.querySelector('.tp-title-input')" >/dev/null 2>&1 || true
  ab keyboard type $name >/dev/null
  ab press Enter >/dev/null
  ab wait --fn "$title?.textContent === '$name'" >/dev/null 2>&1 || true
done
ab eval "document.querySelectorAll('.tp-history .tp-undo')[1].click()" >/dev/null
expect "撤回前一回：后来又改过的名字不动，提示里说一句（防：印出一串编号，看不懂留了什么）" \
  "$title.textContent === '闷三十秒就够' && [...document.querySelectorAll('.toast-message')].some((one) => one.textContent === '已撤回，之后改过的内容保持不变')"
no_page_errors "知识库：主题页改内容"
