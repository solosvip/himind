# 网页检查：详情最底下那本书点开的小面板（browserCheck.sh 拼进来跑，自己开页）：这一条拆出的每一句长到了知识树的哪儿，没长上去的为什么，还拆出了什么。
# 页面地址写 &kbgrown=3x9：每条收藏都拆出九句、长进三个主题（fakeGrown.ts）；&kbpage=whole 那一副的句子在主题页上真有，点得过去。
# 图顺手存一份（HIMIND_KN_SHOTS 指到哪就存哪）。每个 ✓ 后面写着它防什么问题。
shots=${HIMIND_KN_SHOTS:-$HIMIND_WEB_SHOTS}
mkdir -p $shots
G=window.__grown

# 开页，停在 X 的头一条上；$1 是窗口多大，$2 是页面地址里多带的参数
to_item() {
  ab set viewport ${1%x*} ${1#*x} >/dev/null
  open_shell "?sources=all${2:-}"
  ab eval "$(cat $here/knowledgeGrownHelpers.js)" >/dev/null
  on_x
}
# 从别的页回到 X。窄的窗口不自动打开头一条，点一下它
on_x() {
  ab eval "$S.\$('.sb-nav [data-source=x]').click()" >/dev/null
  ab wait --fn "document.querySelectorAll('.list-pane [data-item-id]').length > 1" >/dev/null 2>&1 || true
  ab eval "innerWidth > 1100 || $S.\$('.list-pane [data-item-id]').click()" >/dev/null
  ab wait --fn "!!$G.book()" >/dev/null 2>&1 || true
  steady "document.getElementsByTagName('*').length"
}
# 点那本书，等面板长完
open_grown() {
  ab eval "$G.book().click()" >/dev/null
  ab wait --fn "!!$G.panel() && !$S.animating()" >/dev/null 2>&1 || true
}
# 等页面静下来：换了页、展开了几句以后
still() { ab wait --fn "!$S.animating()" >/dev/null 2>&1 || true; }
tidy="一句一片叶子长在茎上，茎从主题的叶子起、收在最后一片上；左边对成一条线；面板不出窗口、不盖那本书"
is_tidy="([$G.leaves(), $G.lined(), $G.placed()].find((one) => one !== true) ?? true)"

if section 1 拆出了什么; then
to_item 1440x900 '&kbgrown=3x9'
check "拆过的：那本书按下，写着拆出了几句、几条（防：拆过没拆过看着一样，又拆一遍）" \
  "$G.book().getAttribute('aria-pressed') === 'true' && $G.book().dataset.tip === '已存到知识库：13 句说法、3 条其他内容'"
open_grown
expect "点它：三段各写着几句、几条（防：以为拆了没归，去知识库里找不到）" "$G.heads() === '已归入知识树 9 句，未归入知识树 4 句，其他内容 3 条'"
check "树上的照主题分，句数多的在前，一句不少" \
  "JSON.stringify($G.topics().map((one) => [one.name, one.said, one.shown])) === '[[\"手冲发酸怎么调\",\"5 句\",5],[\"水温多少合适\",\"2 句\",2],[\"闷蒸要不要做\",\"2 句\",2]]'
   || JSON.stringify($G.topics())"
check "每句前头的叶子就是它的标记，念得出来（防：有误的那句看着和已证实一样）" \
  "$G.all('.grown-say .tp-mark').map((one) => one.getAttribute('aria-label')).join() === '单一来源,已证实,单一来源,观点,有遗漏,单一来源,有争议,已证实,已过时'
   || $G.all('.grown-say .tp-mark').map((one) => one.getAttribute('aria-label')).join()"
check "没归进去的一句一个原因：AI 说的、自己移掉的、等着归的分得清（防：不知道是丢了还是没轮到）" \
  "$G.notes() === '只是自家的定价，照着做不了什么，已手动移除，待归类，等待归入知识树' || $G.notes()"
expect "$tidy（防：叶子压着字，茎戳出去一截）" "$is_tidy"
check "底下三样：在原文中查看、再整理一次、移出说法" "$G.all('.grown > footer button').map((one) => one.textContent).join() === '在原文中查看,再整理一次,移出说法'"
ab screenshot "$shots/知识库-拆出了什么.png" >/dev/null 2>&1
ab press Escape >/dev/null
expect "按 Esc 收起来，那条收藏还开着（防：连收藏一起关了）" "!$G.panel() && !!$G.book()"
open_grown
ab eval "$G.book().click()" >/dev/null
expect "再点一下那本书也收起来" "!$G.panel()"

open_grown
check "没归进去的几句前面有＋，在待归类里的那句没有：它去那一页定（防：看不出哪几句点得动）" \
  "$G.all('.grown-left button').map((one) => !!$G.q('.icon', one)).join() === 'true,true,false,true'"
ab eval "$G.all('.grown-left button').find((one) => one.textContent.endsWith('已手动移除')).click()" >/dev/null
picks="$G.all('.panel:not([data-leaving]) .pick-row')"
expect "点一句自己移除过的：挑归入哪个主题，这一条已经长进去的几个排在最前（防：移除了就没有放回去的地方）" \
  "$picks.slice(0, 3).map((one) => $G.q('.pick-name', one).textContent).join() === '手冲发酸怎么调,水温多少合适,闷蒸要不要做' && $picks.length > 3"
ab eval "${picks}[1].click()" >/dev/null
expect "挑好：说归到了哪，能撤销、能去看，提示条没被压着（防：小面板又弹回来，盖住「撤销」）" \
  "!$G.panel() && $G.q('.toast:last-child').textContent === '已归入「水温多少合适」撤销查看'"
open_grown
expect "再点开：那一句长在那个主题下面了；$tidy" \
  "$G.heads() === '已归入知识树 10 句，未归入知识树 3 句，其他内容 3 条' && $G.topics()[1].said === '3 句' && $is_tidy"
ab press Escape >/dev/null
ab eval "$G.all('.toast .toast-action').find((one) => one.textContent === '撤销').click()" >/dev/null
open_grown
expect "点「撤销」：回到没归进去的几句里" "$G.heads() === '已归入知识树 9 句，未归入知识树 4 句，其他内容 3 条'"
ab press Escape >/dev/null
no_page_errors "知识库：一条收藏拆出了什么"
fi

if section 2 主题多句子多; then
to_item 1440x900 '&kbgrown=14x99'
open_grown
expect "长进十四个主题的：一行一个主题、写着几句，先都收着（防：九十九句一口气铺下来，找不到想看的主题）" \
  "$G.topics().length === 14 && $G.topics().every((one) => one.shown === 0) && $is_tidy"
ab eval "$G.all('button.grown-count')[1].click()" >/dev/null
still
expect "点「10 句」：展开这一个，别的还收着；$tidy" "$G.topics().map((one) => one.shown).join('') === '010000000000000' && $is_tidy"
ab eval "$G.all('button.grown-count')[1].click()" >/dev/null
expect "再点收回去，茎也没了（防：收起来还留着半截线）" "$G.topics().every((one) => one.shown === 0) && $G.leaves()"

to_item 1728x1000 '&kbgrown=5x40'
open_grown
expect "五个主题的：每个先列几句，后面写着还有几句；茎往下伸到还没露出来的那几句（防：收着的几句不说，以为就这么多）" \
  "($G.topics().map((one) => one.shown).join() === '3,3,3,3,2'
    && $G.all('.grown-more').map((one) => one.textContent).join() === '还有 12 句,还有 5 句,还有 4 句,还有 2 句,还有 3 句'
    && $is_tidy) || $G.topics().map((one) => one.shown).join()"
ab screenshot "$shots/知识库-拆出了什么-很多.png" >/dev/null 2>&1
ab eval "$G.q('.grown-more').click()" >/dev/null
still
expect "点「还有 12 句」：这一个全列出来，茎收在最后一片上，别的还是几句" "$G.topics().map((one) => one.shown).join() === '15,3,3,3,2' && $is_tidy"
check "↓ 从头一行走到最后一行，↑ 走回来：一行不漏，走到的都露在眼前（防：走到面板下面看不见的地方；按了没反应）" "(async () => {
  const rows = $G.all('.grown [data-row]'), list = $G.q('.grown-list'), lost = [];
  const go = async (key) => {
    (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true }));
    await new Promise((next) => requestAnimationFrame(next));
    const at = document.activeElement.getBoundingClientRect(), view = list.getBoundingClientRect();
    if (at.top < view.top - 1 || at.bottom > view.bottom + 1) lost.push(document.activeElement.textContent.slice(0, 8));
    return rows.indexOf(document.activeElement);
  };
  const down = [], up = [];
  for (const _ of rows) down.push(await go('ArrowDown'));
  for (const _ of rows) up.push(await go('ArrowUp'));
  const all = rows.map((_, i) => i).join(), back = [...rows.map((_, i) => i).reverse().slice(1), 0].join();
  return (rows.length > 30 && down.join() === all && up.join() === back && !lost.length)
    || '看不见的：' + lost.join('、') + '；往下 ' + down.join() + '；往上 ' + up.join();
})()"

for size in 1100x700 520x400; do
  to_item $size '&kbgrown=3x9'
  open_grown
  expect "窗口 $size：$tidy（防：窄了伸到窗口外面，按钮点不着）" "$is_tidy"
done
no_page_errors "知识库：拆出很多句的收藏"
fi

if section 3 点了去哪; then
to_item 1440x900 '&kbpage=whole'
open_grown
ab eval "$G.q('.grown-name').click()" >/dev/null
expect "点主题名：进那个主题的一页，面板收起来" \
  "!$G.panel() && document.querySelector('.tp h1')?.textContent === '手冲发酸怎么调' && !document.querySelector('.tp-art [data-on][data-claim]')"
on_x; open_grown
ab eval "$G.all('.grown-say').find((one) => one.textContent.includes('小号滤杯一次最多出 240 毫升')).click()" >/dev/null
expect "点一句：进那个主题，点中的就是这一句，旁边是它凭什么（防：停在页顶，几十句里自己找）" \
  "$G.all('.tp-art [data-on][data-claim]').some((one) => one.textContent.includes('240 毫升'))
    && document.querySelector('.tp-proof header b')?.textContent === '已证实'"
on_x; open_grown
ab eval "$G.button('在原文中查看').click()" >/dev/null
expect "点「在原文中查看」：看这一条的原文哪句能信" "!$G.panel() && !!document.querySelector('.or-sheet') && document.querySelector('.tp h1').textContent === '大意可信，水温那句别照搬'"
on_x; open_grown
ab eval "$G.all('.grown-left button').find((one) => one.textContent.endsWith('待归类')).click()" >/dev/null
expect "点一句待归类的：去「待归类」那一页，好定它放哪" "document.querySelector('.list-pane .tb-h')?.textContent === '待归类' && !!document.querySelector('.kb-wts')"
check "左栏列着四种内容，没有「知识点」：它拆出来的都长在树上（防：两处列着同一批句子，不知道看哪边）" \
  "($G.all('[data-kb-row^=d]').length === 4 && !$G.all('[data-kb-row]').some((one) => one.textContent.includes('知识点')))
    || $G.all('[data-kb-row]').map((one) => one.textContent).join()"
on_x; open_grown
ab eval "$G.q('.grown-other').click()" >/dev/null
expect "点别的内容：进它自己那一页" "document.querySelector('.kb-en h1')?.textContent === '让 AI 排这周先喝哪包'"
on_x; open_grown
ab eval "window.__fakeShell.ai.uses.assistant = 'm00000002'; $G.button('再整理一次').click()" >/dev/null
expect "点「再整理一次」：面板收起，叫助手把这一条再整理一回（防：整理过一回的，想再补没地方点）" \
  "!$G.panel() && document.querySelector('.askbar').hasAttribute('data-open') && window.__fakeShell.assistant.kept.length === 1
    && window.__fakeShell.assistant.kept[0].items.length === 1 || JSON.stringify(window.__fakeShell.assistant.kept)"
no_page_errors "知识库：从一条收藏去它长到的地方"
fi

if section 4 移出; then
to_item 1440x900 '&kbpage=whole'
open_grown
ab eval "$G.button('移出说法').click()" >/dev/null
expect "点「移出说法」：说法都移出去，别的内容留着，说一声（防：以为整条都没了）" \
  "$G.all('.toast .toast-message').at(-1)?.textContent === '已移出知识库' && $G.book().dataset.tip === '已存到知识库：1 条'"
open_grown
expect "再点开：只剩别的内容，不再有「在原文中查看」和「移出」（防：没有说法了还能点移出）" \
  "$G.heads() === '其他内容 1 条' && $G.all('.grown > footer button').map((one) => one.textContent).join() === '再整理一次' && $G.placed()"
ab press Escape >/dev/null
ab eval "$G.all('.toast .toast-action').at(-1).click()" >/dev/null
expect "点「撤销」：原样回来" "$G.book().dataset.tip === '已存到知识库：9 句说法、1 条其他内容'"
ab eval "window.__fakeShell.setOnline(false)" >/dev/null
open_grown
ab eval "$G.button('移出说法').click()" >/dev/null
expect "后台没开：说没移出去，东西还在（防：看着移走了，其实没有）" \
  "$G.all('.toast .toast-message').at(-1)?.textContent.startsWith('无法移出知识库：') && $G.book().dataset.tip === '已存到知识库：9 句说法、1 条其他内容'"

# 刚拆完、只拆了说法的一条：移出去就和没拆过一样
to_item 1440x900
check "没拆过的：那本书没按下，写着「存到知识库」" "$G.book().getAttribute('aria-pressed') === 'false' && $G.book().dataset.tip.startsWith('存到知识库')"
ab eval "window.__fakeShell.ai.uses.assistant = 'm00000002'; $pace.hold('assistant'); $G.book().click()" >/dev/null
expect "没拆过的点它：直接叫助手来整理，不开一块空面板" "document.querySelector('.askbar').hasAttribute('data-open') && window.__fakeShell.assistant.kept.length === 1 && !$G.panel()"
ab eval "document.querySelector('.askbar-stop').click(); document.querySelector('.ask-bar [aria-label=收起]').click()" >/dev/null
# 别的 AI 把正开着的这一条拆成说法
ab eval "(() => { const id = window.__fakeShell.assistant.kept[0].items[0], one = window.__fakeShell.items.find((it) => it.id === id);
  window.__fakeShell.extract.begin([one.source + '/' + one.source_id], ['d0000000001']); })()" >/dev/null
expect "拆完：那本书自己按下，写着几句（防：拆完了还得重开一遍才看得到）" "$G.book().getAttribute('aria-pressed') === 'true' && $G.book().dataset.tip === '已存到知识库：9 句说法'"
open_grown
expect "只有说法的：按钮写「移出知识库」" "$G.heads() === '已归入知识树 6 句，未归入知识树 3 句' && !!$G.button('移出知识库') && $is_tidy"
ab eval "$G.button('移出知识库').click()" >/dev/null
expect "移出去：那本书回到没拆过的样子" "$G.book().getAttribute('aria-pressed') === 'false' && $G.book().dataset.tip.startsWith('存到知识库')"
ab eval "$G.all('.toast .toast-action').at(-1).click()" >/dev/null
expect "撤销：九句都回来" "$G.book().dataset.tip === '已存到知识库：9 句说法'"
no_page_errors "知识库：把说法移出去"
fi
