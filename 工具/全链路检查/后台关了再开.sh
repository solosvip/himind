# 全链路检查的一段（第 1 段第 05 张工单）：窗口开着时新存的不刷新就出现；后台没开时窗口有提示、列表留着；后台起来后自己恢复，没连上那会儿存的也补上。
# 跑检查.sh 拼进来跑（source），用它的 ev、expect、save、stop、start_agent、$rows、$author、$offline。列表这时只有 @e2e_first 一条，跑完是 4 条。
ev "window.__checkMark = 1" >/dev/null
save 9002 e2e_second "全链路检查：窗口开着时存的"
expect "窗口开着时经本地接口存一条：不刷新就出现在最上面" "$rows.length === 2 && ($author)(${rows}[0]) === '@e2e_second' && window.__checkMark === 1"

stop "$agent_pid"; agent_pid=""
expect "后台没开：窗口里有提示，列表留着" "$offline && $rows.length === 2"

# 后台一起来马上存一条：外框隔一秒才再连，这条多半是在外框连上之前存的，外框不会单独报它
# 后台上回被强行结束时留下的临时文件（待定第 67 张）：进程已经没有了的、还开着的各摆一份
scratch=${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null || print -r -- /tmp)}  # 后台自己用的那个：Linux 上是 /tmp
mkdir -p $scratch/himind-后台-9999999-画面 $scratch/himind-后台-$$-画面 && touch $scratch/himind-后台-9999999-画面/1.jpg
start_agent
save 9003 e2e_third "全链路检查：后台刚起来、外框还没连上时存的"
expect "后台起来后提示自己消失，外框没连上那会儿存的也补上（网页全部重取）" \
  "!document.querySelector('[role=status]') && $rows.length === 3 && ($author)(${rows}[0]) === '@e2e_third' && window.__checkMark === 1"
[[ ! -e $scratch/himind-后台-9999999-画面 && -e $scratch/himind-后台-$$-画面 ]] || { print -r -- "✗ 后台启动时没有只删上回留下的临时文件"; exit 1; }
rmdir $scratch/himind-后台-$$-画面
print -r -- "✓ 后台启动时删掉上回没来得及删的临时文件，进程还在的不碰"
save 9004 e2e_fourth "全链路检查：后台重启后存的"
expect "后台重启以后再存一条，照样马上出现" "$rows.length === 4 && ($author)(${rows}[0]) === '@e2e_fourth'"
