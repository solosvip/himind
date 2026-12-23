# 全链路检查的一段（「窗口」这一串最前面）：不该开的一启动就退出。跑检查.sh 拼进来跑（source），用它的 exits_at_once、$ready、$app、$agent_port、$control_port。
# 防：检查版的口子漏到别的 himind 上（本机别的程序就能遥控用户的窗口）
bare=$ready/没装进应用的外框
exits_at_once "没装进检查版的外框带 --check-control" "只有检查版" "$bare" --web $root/web/dist --background --agent-port $agent_port --check-control $control_port
print -r -- "✓ 没装进检查版的外框不认 --check-control，一启动就退出"

# 防：直接双击留在 /tmp 里的检查版，它连上用户在用的后台（17861）。资料库那一条（不写就开用户的正式资料库）只在小测试里验，
# 这里真跑一遍万一没拦住就会在用户的「文稿」里建资料库
exits_at_once "检查版的外框不写端口" "检查版 himind 不连正式的端口" "$app/Contents/MacOS/Shell" --background
exits_at_once "检查版的后台不写端口" "检查版 himind 不连正式的端口" "$app/Contents/MacOS/Agent" --library $work/不该用的资料库 --offline
[[ ! -e $work/不该用的资料库 ]] || { print -r -- "✗ 检查版的后台不写端口时还是建了资料库"; exit 1; }
print -r -- "✓ 检查版的外框、后台不写端口一启动就退出，碰不到用户在用的后台"
