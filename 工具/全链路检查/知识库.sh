# 全链路检查的一段（知识库第 08 张工单）：头一次用知识库的人从头走到尾。空着的那一页指路去选模型 → 一条收藏存到知识库、拆出一句说法 →
# 从详情里那本书看到它在等归类，点头加一根主干，自己归上去、树上长一处、正文写好 → 从正文的一句到它的原文、再回到收藏里那一句 → 第二条写进同一篇 →
# 按存入顺序看 → 看头一条的原文哪句能信 → 一回一回撤回，树又空了，那一句还看得到 → 再拆出一个选题，标成已写、撤回来（第 25 张）→
# 点「存到知识库」，助手想好了摆一屏，点好交出去，写好一页、再整回撤掉（第 42 张）。前面那几段拆说法、归类，走的是别的 AI 拆进来的那条路。
# 收藏是编的，模型是本机的假 AI 服务（怎么答在 假知识库模型.py、假整理模型.py）。
# 只加主干不算正改着主题，归好接着就写，这里等得到；撤回以后要歇两分钟才再写，那一段由后台的检查管。
# 跑检查.sh 拼进来跑（source），接在 AI模型.sh 后面（设置开着、加好了一个模型），用它留下的 $model_id 和 小工具.sh 的 save、ev、check、expect、$rows、$author、$library、$work。
source $here/知识库小工具.sh

# 拆过的，点那本书开的是一个小面板，没长到树上的几句在里面写着为什么
left=".panel:not([data-leaving]) .grown-left"
# 详情里标黄的那几处接起来（不算空白）
marked="[...(CSS.highlights.get('search-hit') ?? [])].map(String).join('').replace(/\\s/g, '')"
# 主题页里收着的一节：点开它，正文才在页上。同一瞬间连点几节只算最后一节，所以一节一节点
unfold() {
  ev "[...document.querySelectorAll('.tp-fold > h2 button[aria-expanded=false]')].find((one) => one.textContent.startsWith('$1')).click(); true" >/dev/null
  expect "点开「$1」这一节" "[...document.querySelectorAll('.tp-fold[data-open] > h2')].some((one) => one.textContent.startsWith('$1'))"
}
# 别的 AI 把 x 上的这一条照一个拆解方向拆进知识库：d0000000001 知识点、d0000000004 选题
split_by() {
  local code=$(curl -s -o $work/拆.json -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
    --data "{\"keys\": [\"x/$1\"], \"directions\": [\"$2\"]}" "http://127.0.0.1:$agent_port/v1/knowledge/extract")
  [[ $code == 200 ]] || { print -r -- "✗ 没能开始拆 x/$1（$code）：$(<$work/拆.json)"; exit 1; }
}
# 没拆过的一条：打开它，拆成说法
save_to_kb() {
  open_saved $2 $3
  split_by $1 d0000000001
}

save 9601 e2e_brew "手冲发酸怎么办？水温先提到 93 度，酸味就收住了。"
save 9602 e2e_grind "还是酸的话，豆子再磨细一格，别急着换豆子。"
save 9603 e2e_light "浅烘豆子要用 95 度以上的水，不然又酸又涩。"

# —— 头一次打开：空着的那一页说现在该做什么
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "离开设置：左栏有「知识库」（防：亮出来以后又藏回去）" "!!document.querySelector('.sb-nav [data-kb]')"
ev "document.querySelector('.sb-nav [data-kb]').click(); true" >/dev/null
expect "头一次打开知识库：写着先给助手选模型（防：空着一页，不知道怎么开始）" \
  "document.querySelector('.kt-first .kt-next span:not([class])')?.textContent === '选择助手使用的模型'"
ev "document.querySelector('.kt-first .kt-next button').click(); true" >/dev/null
for feature in 助手 知识库拆解 知识树沉淀; do
  expect "「前往设置」直接到「AI 功能」：有「$feature」这一行" "!!document.querySelector('.settings [data-row=$feature] button.select:enabled')"
  use_model $feature
done
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "返回：那一页换成下一步，写明会发给谁" \
  "document.querySelector('.kt-first .kt-next')?.textContent.includes('存到知识库') === true
    && document.querySelector('.kt-first .kt-sends')?.textContent.includes('发送给本机服务') === true"

# —— 第一条：拆、待归类、加主干、归上去
ev "document.querySelector('.kt-first .kt-next button').click(); true" >/dev/null
save_to_kb 9601 e2e_brew 水温先提到
expect "拆好了：那本书写着存进去 1 句说法（防：外框不转这条路、后台没去问模型、答的读不懂）" "$book?.dataset.tip === '已存到知识库：1 句说法' || $book?.dataset.tip"
ev "$book.click(); true" >/dev/null
expect "点它：列着拆出的那一句；一根主干都没有时归不上去，写着待归类（防：拆出来没处看，不知道去哪点头）" \
  "document.querySelector('$left button')?.textContent === '水温先提到 93 度待归类' || document.querySelector('$left')?.textContent"
ev "document.querySelector('$left button').click(); true" >/dev/null
expect "左栏列着几个拆解方向，没有「知识点」那一行（防：同一句话树上有，这里又单列一遍）" \
  "(() => { const rows = [...document.querySelectorAll('.sb [data-kb-row^=d]')].map((one) => one.textContent);
    return (rows.length > 1 && !rows.some((one) => /知识点|长到知识树/.test(one))) || rows.join(); })()"
expect "点那一句：到「待归类」，提了一根主干（防：不问用户自己开了一根）" \
  "[...document.querySelectorAll('.kb-wt[data-state=open] .kb-wt-acts button')].some((one) => one.textContent === '新增主干「咖啡」')"
tap ".kb-wt[data-state=open] .kb-wt-acts button" 新增主干
expect "点「新增主干」：办好了，能撤销" "!!document.querySelector('.kb-wt[data-state=done] .kb-wt-done button')"
kb_row tree
expect "后台接着自己归：树上长出「咖啡」，底下一个主题（防：点了头，还得用户自己再归一遍）" \
  "[...document.querySelectorAll('.kt-trunk')].some((one) => one.textContent === '咖啡') && document.querySelectorAll('.kt-name').length === 1"

# —— 从主题的一句，到它的原文，到收藏里那句原话
ev "document.querySelector('.kt-name').click(); true" >/dev/null
expect "点树上那一处：进「手冲发酸怎么调」，开头写着什么情况选什么，「水温」收成一行（防：点了头还要干等两分钟；写的是旧样子，一打开全是字）" \
  "document.querySelector('.tp-art h1')?.textContent === '手冲发酸怎么调' && document.querySelector('.tp-choices .tp-when')?.textContent === '冲出来是酸的'
    && document.querySelector('.tp-fold > h2')?.textContent.startsWith('水温') === true && !$wrote('水温先提到 93')"
unfold 水温
expect "正文在下面，字里没有记号（防：真的号认不出来，原样印在正文里）" \
  "$wrote('水温先提到 93') && !document.querySelector('.tp-art').textContent.includes('[^')"
tap ".tp-say[data-claim]" 水温先提到
expect "点这句：旁边列出它的依据，标题点得进；为什么只写是谁那一处（防：已经不上网了，每句后面还跟着「未上网查证」）" \
  "!!document.querySelector('.tp-proof .tp-entry button') && /^仅.+一处来源$/.test([...document.querySelectorAll('.tp-proof .tp-why')].at(-1)?.textContent ?? '')"
ev "document.querySelector('.tp-proof .tp-entry button').click(); true" >/dev/null
expect "点依据的标题：看那条收藏的原文，点中的就是这一句（防：没有自己一页的，点了去到空处）" \
  "[...document.querySelectorAll('.or-sheet .or-bit[data-on]')].map((one) => one.textContent).join('') === '水温先提到 93 度'"
tap ".or-sheet > header button" 打开原文
expect "点「打开原文」：回到那条收藏，那一句标着黄（防：真的内容.md 里找不到、标不上）" \
  "document.querySelector('.detail-pane .detail-body:not(.detail-ghost)')?.textContent.includes('水温先提到') === true && $marked.includes('水温先提到93度')"

# —— 第二条：补进同一个主题
save_to_kb 9602 e2e_grind 豆子再磨细一格
ev "document.querySelector('.sb-nav [data-kb]').click(); true" >/dev/null
kb_row recent
expect "第二条自己归进同一个主题：「最近更新」头一回说的是它（防：又新开一个一样的主题）" \
  "document.querySelector('.kb-feed > li')?.textContent.includes('手冲发酸怎么调') === true
    && document.querySelector('.kb-feed > li .kb-feed-from')?.textContent.includes('e2e_grind') === true"
expect "两回，都是同一个主题" "[...document.querySelectorAll('.kb-feed > li:not([data-undone])')].length >= 2"
tap ".kb-feed > li[data-on] ul button" 手冲发酸怎么调
expect "点它：到了那一页，多了「研磨」一节，刚才点开的「水温」还开着（防：回来又都收上了，得再点一遍）" \
  "[...document.querySelectorAll('.tp-fold > h2')].map((one) => one.textContent.slice(0, 2)).join().startsWith('水温,研磨')
    && document.querySelector('.tp-fold[data-open] > h2')?.textContent.startsWith('水温') === true"
unfold 研磨
expect "都点开：第二条写进了同一篇，头一条那句还在（防：归进去了，正文还是旧的）" "$wrote('水温先提到 93') && $wrote('豆子再磨细')"
expect "开头的「结论」跟着多了一条：两种情况各选什么、要付出什么，排在正文前头，字里没有记号（防：后台写的样子和网页认的对不上，散成一张表；补进新的一句，结论还是旧的）" \
  "((rows) => rows.map((one) => ['.tp-when', '.tp-held', '.tp-take > span']
        .map((part) => one.querySelector(part).textContent.replace(/[\\s\\u2060]/g, '')).join('｜')).join()
      === '冲出来是酸的｜水温先提到93度｜要等水再烧热一点,水温够了还是酸｜豆子再磨细一格｜要多冲几杯试'
    && rows[0].closest('.tp-sec') === document.querySelector('.tp-art .tp-sec')
  )([...document.querySelectorAll('.tp-art .tp-choices > li[data-row]')])"

# —— 按存入顺序看：先存的那条在前
ev "document.querySelector('.tp-dock-row button').click(); true" >/dev/null
expect "两条收藏以后，底下能按存入顺序看：第 1 条是先存的那条，后存的那句还没来（防：真的存入先后没传到网页，先后反着排）" \
  "document.querySelectorAll('.tp-dock-row button').length === 3 && document.querySelector('.tp-step header b')?.textContent === '第 1 条'
    && document.querySelector('.tp-step .tp-from')?.textContent.includes('e2e_brew') === true && $wrote('水温先提到 93') && !$wrote('豆子再磨细')"
ev "[...document.querySelectorAll('.tp-dock-row button')].at(-1).click(); true" >/dev/null
expect "点「整页」：两句都回来了" "!document.querySelector('.tp-step') && $wrote('水温先提到 93') && $wrote('豆子再磨细')"

# —— 从主题看一条收藏的原文哪句能信，再去那条收藏
tap "[data-src] button.tp-from" e2e_brew
expect "点左边头一条收藏：中间换成它的原文，拆出的那句画着线、长着叶子，旁边写着写进了哪一面（防：外框不转这条路；真的 内容.md 里切不出这一句）" \
  "document.querySelector('.or-sheet')?.textContent.includes('手冲发酸怎么办？水温先提到 93 度') === true
    && [...document.querySelectorAll('.or-sheet .or-bit')].map((one) => one.textContent).join('') === '水温先提到 93 度'
    && document.querySelectorAll('.or-sheet .tp-mkb').length === 1 && document.querySelector('.or-note')?.textContent.includes('写进「水温」') === true"
check "没和别处比出结果的，不写总评：题目还是这一条的标题，叶子旁边不写「未查证」（防：每条都写着没查过，像是哪里没做完）" \
  "document.querySelector('.tp-art h1').textContent === '手冲发酸：水温先提到 93 度' && !document.querySelector('.tp-twig').textContent.includes('查证')"
tap ".or-sheet > header button" 打开原文
expect "点「打开原文」：到了那条收藏，最底下没有「查证」（防：看得到原文，去不了那一条；没查过的也写着总评）" \
  "document.querySelector('.detail-pane .detail-body:not(.detail-ghost)')?.textContent.includes('水温先提到') === true
    && !!document.querySelector('.detail-pane .info-bar [data-act=kb]') && !document.querySelector('.detail-pane .info-bar [data-act=verdict]')"
ev "document.querySelector('.sb-nav [data-kb]').click(); true" >/dev/null
kb_row recent

# —— 撤回：从新的往旧的，一回一回撤，树又空了
undo_turn e2e_grind
undo_turn e2e_brew
kb_row tree
expect "都撤回了：树又空了（防：撤了树上还留着）" "!!document.querySelector('.kt-first') && !document.querySelector('.kt-name')"
sleep 1
check "过一会儿也没有自己又归回去" "!!document.querySelector('.kt-first')"

# —— 收藏原样：两条的 内容.md 一个字没动
for said in "水温先提到 93 度" "豆子再磨细一格"; do
  grep -rqF --include=内容.md $said $library || { print -r -- "✗ 收藏的 内容.md 里找不到「$said」"; exit 1; }
done
print -r -- "✓ 两条收藏的 内容.md 都在（防：拆的时候动了收藏）"

# —— 拆出来的还在；选题：从小面板里再拆出一个，标成已写，撤回来
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
open_saved e2e_brew 水温先提到
ev "$book.click(); true" >/dev/null
expect "拆出来的那一句还在，写着为什么不在树上（防：撤回一归，把拆的也删了）" \
  "document.querySelector('$left')?.textContent === '水温先提到 93 度已撤回' || document.querySelector('$left')?.textContent"
ev "$book.click(); true" >/dev/null
expect "（再点那本书，小面板收起）" "!document.querySelector('.panel:not([data-leaving]) .grown')"
split_by 9601 d0000000004
ev "document.querySelector('.sb-nav [data-kb]').click(); true" >/dev/null
ideas="[...document.querySelectorAll('.sb [data-kb-row^=d]')].find((one) => one.textContent.startsWith('选题'))"
expect "左栏「选题」有 1 条没写的（防：后台回的几种各几个，窗口读不懂）" "($ideas)?.textContent === '选题1'"
ev "($ideas).click(); true" >/dev/null
idea_state="document.querySelector('.kb-pi:not([data-leaving]) .kb-idea')?.textContent"
expect "列表里有它：未写，它要赶的那天早过了（防：后台认不出时效里写的日子）" "$idea_state === '未写可能已过时' || $idea_state"
ev "document.querySelector('.kb-pi .kb-idea-state').click(); true" >/dev/null
expect "点「未写」：小面板开着" "!!document.querySelector('.idea-panel input')"
ev "($type_into)('.idea-panel input', 'https://mp.weixin.qq.com/s/e2e-idea'); true" >/dev/null
tap ".idea-panel button" 已写
expect "贴上链接、标成已写：没写的一条都没有了（防：外框不转这条路）" "!document.querySelector('.kb-pi:not([data-leaving])') && ($ideas)?.textContent === '选题' || ($ideas)?.textContent"
tap .segmented-option 已写
expect "切到「已写」：它在这里，写着发在公众号（防：存的时候漏了链接）" "document.querySelector('.kb-pi .kb-idea-link')?.textContent === '公众号'"
tap .toast-action 撤销
expect "点「撤销」：又是没写的 1 条" "!document.querySelector('.kb-pi:not([data-leaving])') && ($ideas)?.textContent === '选题1' || ($ideas)?.textContent"

# —— 存到知识库：交给助手，一屏里点好，写成一页，整回撤掉
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
open_saved e2e_light 浅烘豆子要用
ev "$book.click(); true" >/dev/null
expect "点那本书：助手读完摆出一屏，推荐的写着「推荐」、没替他勾上（防：外框不转这条路；问的、答的对不上，一直在想）" \
  "(() => { const one = document.querySelector('.ask-form section[data-kind=choices] .ask-pick');
    return one?.getAttribute('aria-checked') === 'false' && one.querySelector('b').textContent === '用浅烘豆子冲一杯不酸的' && !!one.querySelector('.ask-pick-tip'); })()
    && document.querySelector('.ask-form .ask-page b')?.textContent === '浅烘豆子用多热的水'"
ev "document.querySelector('.ask-form section[data-kind=choices] .ask-pick').click(); true" >/dev/null
expect "点上它：按钮写「写到知识树上」" "document.querySelector('.askbar-send')?.textContent.trim() === '写到知识树上'"
ev "document.querySelector('.askbar-send').click(); true" >/dev/null
expect "写好了：停在那一页，里面是照原文写的那一行，页底下记着这一回选了什么（防：真的收藏里核对不上原话，一页都写不成）" \
  "document.querySelector('.tp-art h1')?.textContent === '浅烘豆子用多热的水' && $wrote('95 度以上')
    && document.querySelectorAll('.tp-chose > li').length === 1 && document.querySelector('.tp-chose').textContent.includes('用浅烘豆子冲一杯不酸的')"
ev "document.querySelector('.askbar-undo').click(); true" >/dev/null
expect "撤销：页没了，回到来的那条收藏（防：停在一页已经没有的上面）" \
  "!document.querySelector('.tp-art') && document.querySelector('.detail-pane .detail-body:not(.detail-ghost)')?.textContent.includes('浅烘豆子要用') === true"
ev "document.querySelector('.sb-nav [data-kb]').click(); true" >/dev/null
kb_row tree
expect "树又空了" "!!document.querySelector('.kt-first') && !document.querySelector('.kt-name')"
