# 全链路检查的一段（知识库第 17 张）：打开「自动读取」，存一条，什么都不用点，himind 自己读一遍写进知识树；来了新说法，旧的那句跟着改。
# 没选模型时开关打不开 → 选好、打开，以前存的一条不读 → 以前的一条在小窗里点了才读：新的一页没地方放，点头加一根主干 →
# 打开以后才存的一条自己读：旧的那句换成新的、原来那句划掉留着，右下角说一声 → 「最近更新」里撤回这一回，旧的那句回来 → 叫它写最上面的「结论」→ 关掉。
# 收藏是编的，模型是本机的假 AI 服务（怎么答在 假读收藏模型.py）。刚存进来的要歇 20 秒才读：存早一点，等的时候先走别的几步。
# 用户改了页上一句、整句跟着改的那一问要歇两分钟，这里等不到，由后台的检查管（TopTests、RewordingTests）；「结论」平常要够八句、也要歇，这里照主题页的「重试」叫它马上写。
# 跑检查.sh 拼进来跑（source），接在 AI模型.sh 后面（设置开着、加好了一个模型），用 小工具.sh、知识库小工具.sh 里的，和 $agent_port、$work。
source $here/知识库小工具.sh

study_row() { print -r -- "document.querySelector('.settings [data-row=\"自动读取-$1\"]')"; }
study_switch="document.querySelector('.settings [data-row=保存后自动读取] [role=switch]')"
to_study() {
  ev "document.querySelector('.sb [data-tab=知识库]').click(); true" >/dev/null
  expect "设置「知识库」里有「自动读取」这一组，说$1" "$2"
}
# 主题页里一节一节、一行一行写着什么：小名字和那句话接起来
page_rows="[...document.querySelectorAll('.tp-rows > li:not(.tp-under)')].map((one) =>
  [one.querySelector('b')?.textContent, [...one.querySelectorAll(':scope > span .tp-say')].map((half) => half.textContent).join('')]
    .join('／').replace(/[\\s\\u2060]/g, '')).join('；')"

save 9701 e2e_ratio "手冲粉水比先用 1 比 15。一个人喝，15 克粉就够。先称水再称粉，误差小。"

# —— 打开
to_study "没选模型打不开、去哪选（防：开着的开关其实什么都不做）" \
  "$study_switch?.disabled === true && document.querySelector('.settings [data-row=保存后自动读取] .set-desc').textContent.includes('「知识树沉淀」')"
ev "document.querySelector('.sb [data-tab=\"AI 功能\"]').click(); true" >/dev/null
expect "「AI 功能」里有「知识树沉淀」这一行" "!!document.querySelector('.settings [data-row=知识树沉淀] button.select:enabled')"
use_model 知识树沉淀
to_study "能打开了" "$study_switch?.disabled === false && $study_switch.getAttribute('aria-checked') === 'false'"
ev "$study_switch.click(); true" >/dev/null
expect "打开：以前存的只说还有几条没读，一条都没开始（防：一打开就把以前的全读一遍，花一大笔）" \
  "$study_switch.getAttribute('aria-checked') === 'true' && /^\\d+ 条以前的收藏尚未读取$/.test($(study_row older)?.querySelector('.set-label')?.textContent ?? '')
    && !$(study_row now) && !$(study_row used)"
save 9702 e2e_thinner "粉水比改用 1 比 16，1 比 15 太浓。浅烘的豆子要多加 10 克水。"
expect "打开以后存的一条：排着等读（防：后台不知道存进来了一条）" "$(study_row now)?.querySelector('.set-label')?.textContent.endsWith('还剩 1 条') === true"

# —— 以前的一条，点了才读
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "离开设置" "!document.querySelector('.settings')"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
open_saved e2e_ratio 手冲粉水比
ev "$book.click(); true" >/dev/null
expect "以前的一条：小窗里有「读进知识树」，先勾着" "document.querySelector('$in_sheet .save-row[data-direction=read][aria-checked=true] .save-name')?.textContent === '读进知识树'"
ev "for (const row of document.querySelectorAll('$in_sheet .save-row[aria-checked=true]:not([data-direction=read])')) row.click(); true" >/dev/null
expect "一个方向都不拆、只读：能开始，不用再选拆解的模型（防：读用的是另一个模型，却说还没选）" \
  "document.querySelectorAll('$in_sheet .save-row[aria-checked=true]').length === 1
    && !!document.querySelector('$in_sheet .sheet-foot [data-variant=primary]:enabled')"
ev "document.querySelector('$in_sheet .sheet-foot [data-variant=primary]').click(); true" >/dev/null
expect "点「开始」：小窗收起" "!document.querySelector('$in_sheet')"
ev "document.querySelector('.sb-nav [data-kb]').click(); true" >/dev/null
kb_row waiting
heap="document.querySelector('.kb-wt-loose')"
expect "读好了：新的一页在「待归类」等着，写着要一根主干（防：答的读不懂；没地方放的一页哪儿都找不到）" \
  "$heap?.querySelector('[data-page] b')?.textContent === '手冲粉水比'
    && [...$heap.querySelectorAll('.kb-wt-acts button')].some((one) => one.textContent === '新增主干「咖啡」')"
tap ".kb-wt-loose .kb-wt-acts button" 新增主干
expect "点「新增主干」：放上去了" "$heap?.dataset.state === 'done'"
kb_row tree
expect "树上长出「咖啡」，底下是这一页" \
  "[...document.querySelectorAll('.kt-trunk')].some((one) => one.textContent === '咖啡')
    && [...document.querySelectorAll('.kt-name')].map((one) => one.textContent).join() === '手冲粉水比'"
ev "document.querySelector('.kt-name').click(); true" >/dev/null
expect "点开：三句各一行，左边是小名字（防：读进去了，页上是空的）" "$page_rows === '粉水比／先用1比15；一个人／15克粉就够；先后／先称水再称粉' || $page_rows"

# —— 打开以后存的一条，什么都没点
expect "开着这一页等：新存的那条自己读了，旧的那句换成新的，多了一行（防：读完了，开着的页还是旧的）" \
  "$page_rows.startsWith('粉水比／用1比16；') && $page_rows.includes('浅烘／多加10克水') || $page_rows"
expect "右下角说一声写到了哪（防：自己写了东西，用户不知道）" "[...document.querySelectorAll('.toast-message')].some((one) => one.textContent.startsWith('已补充到「手冲粉水比」'))"
tap ".tp-rows .tp-row-act" 改过
expect "点「改过」：原来那句划掉留着（防：改了就找不到原来怎么说的）" "document.querySelector('.tp-rows .tp-old s')?.textContent.includes('1 比 15') === true"

# —— 撤回这一回
kb_row recent
undo_turn e2e_thinner
kb_row tree
ev "document.querySelector('.kt-name').click(); true" >/dev/null
expect "撤回以后：旧的那句回来，多出来的一行没了（防：撤了一半）" "$page_rows === '粉水比／先用1比15；一个人／15克粉就够；先后／先称水再称粉' || $page_rows"

# —— 最上面的「结论」
page_id=$(curl -s "http://127.0.0.1:$agent_port/v1/knowledge/tree" | python3 -c 'import json, sys; print(json.load(sys.stdin)["recent"][0]["id"])')
curl -s -o /dev/null -X POST -H 'Content-Type: application/json' --data "{\"id\": \"$page_id\"}" "http://127.0.0.1:$agent_port/v1/knowledge/extract/retry"
expect "叫它写最上面：开着的页开头多了「结论」，什么情况选什么、要付出什么（防：那一问答的读不懂，一直没有结论）" \
  "['.tp-when', '.tp-held', '.tp-take > span'].map((part) => document.querySelector('.tp-choices > li ' + part)?.textContent
    .replace(/[\\s\\u2060]/g, '')).join('｜') === '平常冲｜照粉水比称｜要备一台秤'"

# —— 花了多少、关掉
ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
to_study "今天读了 2 条" "$(study_row used)?.querySelector('.set-label')?.textContent === '今天已读取 2 条' && !$(study_row now)"
ev "$study_switch.click(); true" >/dev/null
expect "关掉：几行收起来" "$study_switch.getAttribute('aria-checked') === 'false' && !$(study_row used)"
