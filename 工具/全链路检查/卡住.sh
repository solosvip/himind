# 全链路检查的一段：窗口发现后台卡住（待定 33，docs/adr/0013）。跑检查.sh 拼进来跑（source），接在「后台重启以后再存一条」后面，
# 用它的 ev、expect、stop、start_agent、$app、$work、$library、$agent_port、$agent_pid、$rows、$author，
# 自己发现卡住.sh 的 stall、exits_stalled、restart_logged。列表这时是 4 条，最上面 @e2e_fourth。
# 叫正在用的后台卡住，外框隔 5 秒问一回（--pulse 5），没回音就让网页说正在重新启动、给后台发信号；后台记下是窗口发现的再退出。
# 系统照 KeepAlive 再开（检查版没登记自启，这里替系统开），窗口自己接上。每个 ✓ 后面写着它防什么问题。

# —— 后台卡住（待定 33）：进程还在、资料库占着不回话，推送那条连接照样挂着。窗口隔 5 秒问一回（--pulse 5），5 秒没回音就说正在重新启动、
# 给后台发信号；后台记下卡在哪再退出。系统照 KeepAlive 再开（检查版没登记自启，这里自己再开），窗口自己接上
# 先关了再开，开好马上叫它卡住：窗口多半还没轮到问它，手里是旧的进程号，防信号发给旧的那个、谁也收不到（待定 222）
stop "$agent_pid"; agent_pid=""
start_agent
stall $agent_port 120
expect "后台卡住不回话：窗口说正在重新启动，列表留着（防：2026-11-27 后台卡住时窗口一片空白、什么都不说）" "document.querySelector('.app-offline[data-restarting]')?.textContent.trim() === '后台没有响应，正在重新启动' && $rows.length === 4"
exits_stalled $agent_pid "窗口发了信号的后台" || { tail -5 $work/后台.log; exit 1; }
agent_pid=""
restart_logged $library 窗口发现没有响应 || { print -r -- "后台的日志："; tail -5 $work/后台.log; exit 1; }
print -r -- "✓ 窗口给卡住的后台发了信号：后台记下是窗口发现的、各条线停在哪，自己退出（防：卡住的后台一直占着，系统以为它好好的）"
expect "后台退出到再开起来那几秒：还说正在重新启动，不跳成「后台没开」" "!!document.querySelector('.app-offline[data-restarting]')"
start_agent
expect "后台再开起来：那一行自己消失，列表还是 4 条（防：后台重开了窗口还挂着提示、不再接上）" "!document.querySelector('[role=status]') && $rows.length === 4 && ($author)(${rows}[0]) === '@e2e_fourth'"
