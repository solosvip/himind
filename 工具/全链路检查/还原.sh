# 全链路检查的一段：从备份还原（第 1 段第 30 张工单）。跑检查.sh 拼进来跑（source），接在备份.sh、备份到服务器.sh 后面：备份盘里已经有备份；
# 用它的 ev、expect、start_agent、stop、$app、$work、$library、$agent_pid，备份.sh 的 $backup_pw、$backup_disk。
# 像换了新 Mac：关掉后台，换一个空的资料库再开；在真窗口的设置「备份」里点「从备份还原」，外框回备份盘（--pick-folder 那个，选的是「himind备份」外面那一层），
# 输备份密码、找备份、开始还原。后台拿回数据库以后照规矩退出（正式版由系统照 KeepAlive 再开起来；检查版没登记自启，这里替系统再开一次），开的时候换上拿回来的数据库；
# 网页整页重开一次，还落在设置「备份」，接着下完、逐个核对。还原出来的收藏和备份里的一个字节不差，数据库的条数一样，回到列表看得到。
library=$work/新Mac资料库
stop $agent_pid
start_agent
restore_row=".settings [data-row=从备份还原]"
sheet_button="(label) => [...document.querySelectorAll('.sheet button')].find((b) => b.textContent === label)"
expect "换成空的资料库：「从备份还原」问是不是换了新 Mac，按钮能点" "document.querySelector('$restore_row .set-label')?.textContent === '更换 Mac 后还原' && document.querySelector('$restore_row .set-end button')?.disabled === false"
ev "document.querySelector('$restore_row .set-end button').click(); true" >/dev/null
expect "点「从备份还原」：滑下还原的窗口" "document.querySelector('.sheet .sheet-title')?.textContent === '从备份还原'"
ev "document.querySelector('.sheet [data-field=path] button').click(); true" >/dev/null
expect "选外接硬盘或文件夹：外框回备份盘" "document.querySelector('.sheet [data-field=path] button')?.textContent === '「备份盘」'"
ev "(() => { const box = document.querySelector('.sheet [data-field=backup_password] input'); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(box, '$backup_pw'); box.dispatchEvent(new Event('input', { bubbles: true })); return true; })()" >/dev/null
expect "输了备份密码：「找备份」能点" "($sheet_button)('查找备份')?.disabled === false"
ev "($sheet_button)('查找备份').click(); true" >/dev/null
expect "点「找备份」：后台用应用里带的 restic 打开备份盘，说找到了今天的那一份（防：外框不转这条路、选外面那一层认不出）" "/^已找到：今天 \\d+:\\d\\d 的备份/.test(document.querySelector('.sheet .set-form-status')?.textContent ?? '') && !!($sheet_button)('开始还原')"
ev "window.__beforeRestore = true; ($sheet_button)('开始还原').click(); true" >/dev/null
for _ in {1..300}; do kill -0 $agent_pid 2>/dev/null || break; sleep 0.1; done
kill -0 $agent_pid 2>/dev/null && { print -r -- "✗ 后台 30 秒还没拿回数据库、退出：$(tail -5 $work/后台.log)"; exit 1; }
wait $agent_pid 2>/dev/null && quit=0 || quit=$?
[[ $quit == 0 ]] && grep -q "从备份还原：退出，等系统再开起来" $work/后台.log || { print -r -- "✗ 后台不是拿回数据库以后照规矩退出的（退出码 $quit）：$(tail -5 $work/后台.log)"; exit 1; }
print -r -- "✓ 后台拿回数据库以后照规矩退出（正式版由系统照开机自启的 KeepAlive 马上再开起来）"
start_agent
grep -q "从备份还原：换上了拿回来的数据库" $work/后台.log || { print -r -- "✗ 后台再开起来没换上拿回来的数据库：$(tail -5 $work/后台.log)"; exit 1; }
print -r -- "✓ 后台再开起来时，打开资料库之前换上了拿回来的数据库"
expect "网页整页重开一次，还落在设置「备份」（防：列表、侧栏还是空资料库的；重开以后不知道还原到哪了）" "window.__beforeRestore === undefined && !!document.querySelector('$restore_row') && document.querySelector('.list-pane .tb-h')?.textContent === '备份'"
expect "接着下完、逐个核对：写还原好了、都核对过（防：后台重开以后没接着下）" "document.querySelector('$restore_row .set-label')?.textContent === '还原完成' && /条收藏已全部下载并逐一核对$/.test(document.querySelector('$restore_row .set-desc')?.textContent ?? '')"
fresh=$work/还原核对
RESTIC_PASSWORD=$backup_pw "$app/Contents/MacOS/restic" --repo $backup_disk/himind备份 --cache-dir $work/restic缓存 restore latest --target $fresh >$work/还原核对.log 2>&1 || { print -r -- "✗ 用 restic 还原核对用的那一份没成：$(tail -3 $work/还原核对.log)"; exit 1; }
diff -r $fresh/收藏 $library/收藏 >$work/还原差别2.log 2>&1 || { print -r -- "✗ 还原到新资料库的收藏和备份里的不一样：$(head -5 $work/还原差别2.log)"; exit 1; }
want=$(sqlite3 "file:$fresh/.备份快照/核心库.sqlite?mode=ro" "select count(*) from items")
got=$(sqlite3 "file:$library/数据库/核心库.sqlite?mode=ro" "select count(*) from items")
[[ $want == $got && $got -gt 0 ]] || { print -r -- "✗ 新资料库里的收藏条数不对：$got（备份里 $want 条）"; exit 1; }
print -r -- "✓ 还原到新资料库：收藏里的文件和备份里的一个字节不差，数据库里 ${got} 条收藏一条不少"
ev "document.querySelector('.sb [data-leave]').click(); true" >/dev/null
expect "回到列表：拿回来的收藏都在（防：网页还在读空资料库那时候的列表）" "document.querySelectorAll('.item-row').length > 0"
