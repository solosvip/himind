# 全链路检查的一段（规格「测试决定」几种模式，第 1 段第 38 张工单）：每一串的基础功能都是不开语义搜索跑的。
# 后台没去加载模型：资料库里「模型」「运行环境」两个文件夹是空的，后台这会儿也没开着别的程序（模型要另起 Python 跑）。
# 跑检查.sh 拼进来跑（source），每一串都跑：「备份」那一串在换资料库（还原.sh）之前，别的串在最后。用它的 $library、$agent_pid。
leftover=$(find $library/模型 $library/运行环境 -mindepth 1 2>/dev/null | head -3)
[[ -z $leftover ]] || { print -r -- "✗ 没开语义搜索，资料库里却有模型或运行环境的文件：$leftover"; exit 1; }
# 应用里带的 restic 不算：「从备份恢复」做完，后台自己会再备份一回，走到这里时可能正在备份
children=$(pgrep -P $agent_pid 2>/dev/null || true)
# 状态是 Z 的也不算：已经退出了，只是后台还没来得及收走。Mac 上正在退出的那一下写成 ?E，名字只剩括号里的 restic，也不算
[[ -z $children ]] || children=$(ps -o pid=,stat=,command= -p ${(j:,:)${(f)children}} | awk '$2 !~ /[ZE]/' | grep -vF "$app/Contents/MacOS/restic " || true)
[[ -z $children ]] || { print -r -- "✗ 没开语义搜索，后台却开着别的程序：$children"; exit 1; }
print -r -- "✓ 不开语义搜索：上面的基础功能都照常，后台没去加载模型（资料库里没有模型和运行环境的文件，后台没开着别的程序）"
