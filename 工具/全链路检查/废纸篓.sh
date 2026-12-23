# 全链路检查的一段：废纸篓和撤销（第 15 张工单）。跑检查.sh 拼进来跑（source），接在「详情」那段后面：带图的那条开着，列表 5 条。
# 用它的 ev、expect、stop、start_agent、$rows、$author、$offline、$agent_pid、$agent_port；这里定的 $press、$binned 后面「多选」那段接着用。
# ⌘⌫ 移到废纸篓、⌘Z 撤回来；后台重启以后还在废纸篓里；彻底删了重启以后也没了。
press="(code, key) => window.dispatchEvent(new KeyboardEvent('keydown', { code, key, metaKey: true, bubbles: true, cancelable: true }))"
binned="(document.querySelector('.sb [data-scope=\"废纸篓\"] .nav-row-count')?.textContent ?? '')"
media_row="$rows.some((row) => ($author)(row) === '@e2e_media')"
ev "($press)('Backspace', 'Backspace'); true" >/dev/null
# 没过时印出窗口里那会儿的样子、焦点在哪、提示条写什么，和后台废纸篓里有什么（待定第 135 张）：
# 分得清是按键没进网页（后台废纸篓空着、焦点在别处），还是请求发了没成、网页把那条又放回来了（有提示条，或后台那边已经在废纸篓里）
binned_scene="JSON.stringify({ rows: $rows.map($author), binned: $binned,
  open: document.querySelector('.tweet-detail-author')?.textContent, status: document.querySelector('[role=status]')?.textContent,
  focus: [document.hasFocus(), document.activeElement?.tagName, document.activeElement?.className] })"
binned_ok="$rows.length === 4 && !$media_row && $binned === '1' && document.querySelector('.tweet-detail-author')?.textContent === '@e2e_fourth'"
expect "开着带图的那条按 ⌘⌫：它进了废纸篓，列表里没了，侧栏废纸篓写着 1，详情换成下面一条（防：后台没记下、侧栏数字不变、右边一下子空掉）" "$binned_ok" || {
  print -r -- "  窗口里：$(ev "$binned_scene")"
  print -r -- "  后台废纸篓：$(curl -s --max-time 2 "http://127.0.0.1:$agent_port/v1/items?trash=1" | head -c 800)"
  exit 1
}
ev "($press)('KeyZ', 'z'); true" >/dev/null
expect "按 ⌘Z：撤回来了，回到列表最上面，废纸篓空了（防：撤销只在网页里变、后台还当它在废纸篓里）" "$rows.length === 5 && ($author)(${rows}[0]) === '@e2e_media' && $binned === ''"
ev "${rows}[0].click(); true" >/dev/null
expect "再打开它" "document.querySelector('.tweet-detail-author')?.textContent === '@e2e_media'"
ev "($press)('Backspace', 'Backspace'); true" >/dev/null
expect "再按 ⌘⌫：又进了废纸篓" "$rows.length === 4 && !$media_row && $binned === '1'"

stop "$agent_pid"; agent_pid=""
expect "后台停了" "$offline"
start_agent
expect "后台重启以后它还在废纸篓里（防：放进废纸篓只记在内存里，重启就回来了）" "!document.querySelector('[role=status]') && $rows.length === 4 && !$media_row && $binned === '1'"

ev "document.querySelector('.sb [data-scope=\"废纸篓\"]').click(); true" >/dev/null
expect "到废纸篓：只有它一条" "$rows.length === 1 && ($author)(${rows}[0]) === '@e2e_media'"
ev "${rows}[0].click(); true" >/dev/null
expect "打开它" "document.querySelector('.tweet-detail-author')?.textContent === '@e2e_media'"
ev "($press)('Backspace', 'Backspace'); true" >/dev/null
expect "在废纸篓里按 ⌘⌫：先问一声，删了无法恢复" "document.querySelector('.confirm-backdrop:not([data-leaving]) .confirm')?.textContent.includes('删除后无法恢复') === true"
ev "document.querySelector('.confirm-backdrop:not([data-leaving]) [data-answer=yes]').click(); true" >/dev/null
expect "点「彻底删除」：废纸篓空了" "!document.querySelector('.confirm-backdrop:not([data-leaving])') && $rows.length === 0 && $binned === ''"

stop "$agent_pid"; agent_pid=""
expect "后台又停了" "$offline"
start_agent
expect "后台重启以后废纸篓还是空的，全部推文剩 4 条（防：彻底删除没落到资料库里）" "!document.querySelector('[role=status]') && $rows.length === 0 && $binned === ''"
ev "document.querySelector('.sb [data-scope=\"\"]').click(); true" >/dev/null
expect "全部推文剩 4 条，没有它" "$rows.length === 4 && !$media_row"
