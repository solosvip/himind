# 全链路检查的一段（第 16 张工单）：⌘A 全选，按 S 几条一起标星落到后台、一次记下，⌘Z 一下一起撤回。
# 跑检查.sh 拼进来跑（source），接在 废纸篓.sh 后面：列表 4 条。用它的 ev、expect、$rows、$press、$key、$starred。
ev "window.__st0 = $starred; ($press)('KeyA', 'a'); true" >/dev/null
expect "按 ⌘A：4 条都选上，列表工具栏写「已选 4 条」（防：⌘A 被菜单栏接走，选上的是整页的字）" \
  "$rows.filter((row) => row.hasAttribute('data-selected')).length === 4 && document.querySelector('.list-pane .tb-h')?.textContent === '已选 4 条'"
ev "($key)('KeyS', 's'); true" >/dev/null
expect "按 S：4 条一起标上星（防：只标了详情开着的那一条）" "$starred === 4"
ev "($press)('KeyZ', 'z'); true" >/dev/null
expect "按 ⌘Z：4 条一起撤回原来的样子（防：后台一条一条记，一次只撤回一条）" "$starred === window.__st0"
ev "($key)('Escape', 'Escape'); true" >/dev/null
expect "Esc 退出多选" "$rows.filter((row) => row.hasAttribute('data-selected')).length <= 1"
