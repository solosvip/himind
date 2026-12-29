# 全链路检查的一段（知识库第 07 张）：其他 AI 照着复制来的说明，真的查得到收藏和知识库；挡住的一条、关掉以后都查不到。
# 设置里打开「允许其他 AI 查阅」→ 复制接入说明 → 只拿说明里的地址和密钥去连，搜得到、读得到 → 右键一条「不给其他 AI 看」，马上搜不到也读不到
# → 打开「允许其他 AI 存入」，存一篇文档、一个网址，窗口里都看得到 → 关掉开关，同一把密钥不管用了。主题里的话怎么挡在后台的 ReaderGateTests 里查，这里只走一条收藏。
# 跑检查.sh 拼进来跑（source），接在 知识库.sh 后面：库里有 @e2e_brew（9601）、@e2e_grind（9602）两条推文，各拆出了一条知识点，9601 还有一个选题。
# 用它们的 ev、expect、pasteboard、$bundle_id、$rows、$author、$work。

# 照 MCP 的写法问一句（方法、参数）：状态码写进 $asked，回话放在 $work/问.json
ask_himind() {
  asked=$(curl -s --max-time 20 -o $work/问.json -w '%{http_code}' -X POST -H "$guide_key" \
    -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
    --data "{\"jsonrpc\": \"2.0\", \"id\": 1, \"method\": \"$1\", \"params\": $2}" "$guide_address")
}
# 用一个工具（名字、参数）：回的那段字写进 $told
use_himind() {
  ask_himind tools/call "{\"name\": \"$1\", \"arguments\": $2}"
  told=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["result"]["content"][0]["text"])' $work/问.json 2>/dev/null) \
    || told="回的不是工具的结果（$asked）：$(cat $work/问.json)"
}
reader_no() { print -r -- "✗ $1"; print -r -- "  回的是（$asked）：${told[1,600]}"; exit 1; }
to_readers() {
  ev "document.querySelector('[data-foot=settings]').click(); true" >/dev/null
  expect "打开设置，有「给其他 AI 用」这一页" "!!document.querySelector('.sb [data-tab=\"给其他 AI 用\"]')"
  ev "document.querySelector('.sb [data-tab=\"给其他 AI 用\"]').click(); true" >/dev/null
  expect "读到后台记着的，开关能点了" "!!document.querySelector('.settings [data-row=查阅] [role=switch]:enabled')"
}

# —— 打开开关、复制说明
to_readers
expect "默认关着，没有「接入说明」（防：没点过头就给看了）" \
  "document.querySelector('[data-row=查阅] [role=switch]').getAttribute('aria-checked') === 'false' && !document.querySelector('[data-row=接入说明]')"
ev "document.querySelector('[data-row=查阅] [role=switch]').click(); true" >/dev/null
expect "打开：多出「接入说明」（防：外框不转这条路）" "!!document.querySelector('[data-row=接入说明] button:enabled')"
pasteboard "\$.NSPasteboard.pasteboardWithName('$bundle_id').clearContents" >/dev/null
ev "document.querySelector('[data-row=接入说明] button').click(); true" >/dev/null
expect "点「复制」：提示已复制" "[...document.querySelectorAll('.toast-message')].some((one) => one.textContent === '已复制接入说明')"
guide=$(pasteboard "ObjC.unwrap(\$.NSPasteboard.pasteboardWithName('$bundle_id').stringForType(\$.NSPasteboardTypeString))")
guide_address=$(print -r -- "$guide" | sed -n 's/^- 地址：//p')
guide_key=$(print -r -- "$guide" | sed -n 's/^- 请求头：//p')
[[ $guide_address == http://127.0.0.1:*/mcp && $guide_key == "Authorization: Bearer hm-"* ]] \
  || { print -r -- "✗ 说明里没写清地址和密钥（地址「$guide_address」，密钥有 ${#guide_key} 个字）"; exit 1; }
print -r -- "✓ 说明里写着地址和密钥"

# —— 只拿说明里写的去连
ask_himind tools/list '{}'
tools=$(python3 -c 'import json, sys
print(" ".join(one["name"] for one in json.load(open(sys.argv[1]))["result"]["tools"]))' $work/问.json 2>/dev/null) || tools=""
told=$tools
[[ $asked == 200 && $tools == "search read tree" ]] || reader_no "照说明连上，该有搜索、阅读、看知识树三个工具"
print -r -- "✓ 照说明连上了，有搜索、阅读、看知识树三个工具（防：说明里的地址或密钥是错的，对方装好了也连不上）"
use_himind search '{"query": "手冲发酸"}'
[[ $told == *"编号 x/9601"* && $told == *"## 知识库"*"水温先提到 93 度"* ]] || reader_no "搜「手冲发酸」，该有 @e2e_brew 那条收藏，和它拆出的知识点"
use_himind read '{"id": "x/9601"}'
[[ $told == *"水温先提到 93 度，酸味就收住了"* ]] || reader_no "照搜到的编号读，该是那条收藏的原文"
print -r -- "✓ 搜得到收藏和它拆出的知识点，照编号读得到原文"

# —— 挡住一条
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "离开设置" "!document.querySelector('.settings')"
ev "document.querySelector('.sb-nav [data-source=x]').click(); true" >/dev/null
brew_row="$rows.find((row) => ($author)(row) === '@e2e_brew')"
menu_items="[...document.querySelectorAll('.menu:not([data-leaving]) .menu-item')]"
brew_menu() {
  expect "列表里有 @e2e_brew 那一条" "!!$brew_row"
  ev "(() => { const r = $brew_row.getBoundingClientRect(); $brew_row.dispatchEvent(new MouseEvent('contextmenu',
    { bubbles: true, cancelable: true, clientX: r.left + 40, clientY: r.top + 20 })); return true; })()" >/dev/null
  expect "右键它：菜单里有「$1」" "$menu_items.some((one) => one.textContent.includes('$1'))"
  ev "$menu_items.find((one) => one.textContent.includes('$1')).click(); true" >/dev/null
  expect "点「$1」：提示「$2」" "[...document.querySelectorAll('.toast-message')].some((one) => one.textContent === '$2')"
}
brew_menu "不给其他 AI 看" "其他 AI 将无法查阅此内容"
use_himind search '{"query": "手冲发酸"}'
[[ $asked == 200 && $told != *9601* && $told != *e2e_brew* && $told != *"水温先提到"* ]] || reader_no "挡住以后，搜出来的里还有它（或者它拆出的知识点）"
use_himind search '{"query": "豆子再磨细一格"}'
[[ $told == *"编号 x/9602"* && $told != *9601* ]] || reader_no "只挡了一条，另一条 @e2e_grind 该照旧搜得到"
use_himind read '{"id": "x/9601"}'
[[ $told == "找不到这条收藏"* ]] || reader_no "挡住以后，照编号还读得到它"
print -r -- "✓ 挡住的那条马上搜不到、读不到，它拆出的知识点也不给；另一条照旧（防：标了没用，或者把别的一起挡了）"
brew_menu "允许其他 AI 看" "其他 AI 可以查阅此内容"
use_himind read '{"id": "x/9601"}'
[[ $told == *"水温先提到 93 度"* ]] || reader_no "又允许了，该读得到"
print -r -- "✓ 改成允许，又读得到"

# —— 往里存
to_readers
expect "「允许其他 AI 存入」默认关着" "document.querySelector('[data-row=存入] [role=switch]').getAttribute('aria-checked') === 'false'"
use_himind save_note '{"title": "没点过头的一篇", "text": "不该存进来", "by": "编的助手"}'
[[ $told == *"没有允许其他 AI 存入"* ]] || reader_no "没打开存入，硬存该被拒绝"
ev "document.querySelector('[data-row=存入] [role=switch]').click(); true" >/dev/null
expect "打开存入（防：外框不转、后台没记）" "document.querySelector('[data-row=存入] [role=switch]').getAttribute('aria-checked') === 'true'"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "离开设置，去存" "!document.querySelector('.settings')"
use_himind save_note '{"title": "编的笔记：周末/野餐带什么", "text": "垫子要防潮的那一面朝下。", "by": "编的助手"}'
[[ $told == "已存入 himind 的「文件」"* ]] || reader_no "存一篇文档，该回存进了「文件」"
note_id=${told##*编号 }
use_himind read "{\"id\": \"$note_id\"}"
[[ $told == *"垫子要防潮的那一面朝下"*"由 编的助手 在对话中整理"* ]] || reader_no "照回的编号读，该是刚存的那篇，文末写着谁整理的"
expect "左栏「收藏」里冒出「文件」（防：其他 AI 存的，开着的窗口不知道）" "!!document.querySelector('.sb [data-source=file]')"
ev "document.querySelector('.sb [data-source=file]').click(); true" >/dev/null
expect "窗口里「文件」多出这一篇，没点过头的那篇不在（防：说存好了，窗口里却没有）" \
  "document.querySelector('.list-pane').textContent.includes('周末 野餐带什么') && !document.body.textContent.includes('没点过头的一篇')"
use_himind save_link '{"url": "https://picnic.example.com/made-up"}'
[[ $told == *"收件箱"* ]] || reader_no "普通网页该进收件箱，请用户在 Chrome 里打开"
use_himind add_to_knowledge '{"ids": ["x/9601"], "directions": ["知识点"]}'
[[ $told == *"没有重拆"* ]] || reader_no "@e2e_brew 照「知识点」拆过，不该再花一回钱"
print -r -- "✓ 存得进文档和网址，拆过的不重拆；没打开时存不进"

# —— 关掉
to_readers
ev "document.querySelector('[data-row=查阅] [role=switch]').click(); true" >/dev/null
expect "关掉：接入说明收起来" "!document.querySelector('[data-row=接入说明]') && !!document.querySelector('[data-row=查阅] [role=switch]:enabled')"
use_himind search '{"query": "手冲发酸"}'
[[ $asked == 403 && $told != *9601* ]] || reader_no "关掉以后，同一把密钥该回 403、什么都不给"
print -r -- "✓ 关掉以后，同一把密钥马上不管用（防：关了还给看）"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "离开设置，回到列表" "!document.querySelector('.settings') && $rows.length > 0"
