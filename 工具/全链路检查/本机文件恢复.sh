# 全链路检查的一段：拖进来的文件归备份整理管（电脑上的文件第 05 张）：备份一回；资料库里那份原件在访达里删掉，再备份一回比出来；
# 设置「备份」的「整理备份」里列出这一个，开始整理以后原样回来。跑检查.sh 拼进来跑（source），接在 备份准备.sh 后面：密码、备份盘都好了。
# 用它的 ev、expect、$work、$library、$agent_port，等备份.sh 的 backup_now。拖进窗口那一下在 本机文件.sh 查（要真窗口）；
# 这里照外框的做法直接交给后台：先拷进资料库的暂存处（一个文件一个文件夹），再叫后台收。
local_from=$work/拖进来的
mkdir -p $local_from
print -r -- $'# 全链路笔记\n\n按意思搜得到的一句话。' >$local_from/全链路笔记.md
local_token=$(python3 -c 'import uuid; print(str(uuid.uuid4()).upper())')
mkdir -p $library/缓存/添加中/$local_token
cp $local_from/全链路笔记.md $library/缓存/添加中/$local_token/
code=$(curl -s -o $work/收文件.txt -w '%{http_code}' -X POST -H 'Content-Type: application/json' \
  --data "{\"staged\":\"$local_token/全链路笔记.md\",\"bytes\":$(wc -c <$local_from/全链路笔记.md | tr -d ' ')}" "http://127.0.0.1:$agent_port/v1/local-files/add")
[[ $code == 200 ]] || { print -r -- "✗ 后台没收下这个文件（$code）：$(cat $work/收文件.txt)"; exit 1; }
local_kept=( $library/收藏/文件/*全链路笔记(N/) )
(( ${#local_kept} == 1 )) || { print -r -- "✗ 资料库里没有这个文件：$(ls -R $library/收藏/文件 2>&1)"; exit 1; }

local_backup() {
  # 第二回来时已经在设置里，左下角那颗按钮不在
  ev "document.querySelector('[data-foot=settings]')?.click(); true" >/dev/null
  expect "回到设置" "!!document.querySelector('.sb [data-tab=备份]')"
  ev "document.querySelector('.sb [data-tab=备份]').click(); true" >/dev/null
  backup_now "$1"
}
local_row="document.querySelector('.settings [data-row=整理备份]')"
local_sheet="document.querySelector('.sheet[aria-label=\"整理备份\"]:not([data-leaving])')"
local_in_sheet="(label) => [...$local_sheet.querySelectorAll('button')].find((one) => one.textContent.trim().startsWith(label))"
local_backup "拖进来的几个文件备份进去"
local_lost="${local_kept[1]}/全链路笔记.md"
rm "$local_lost"
local_backup "原件在访达里删了以后再备份一回"
expect "原件在访达里删了、再备份一回：整理备份那一行写本机异常（防：拖进来的文件丢了不说）" \
  "/本机异常 \\d+ 条/.test($local_row?.querySelector('.set-desc')?.textContent ?? '')"
ev "$local_row.querySelector('button').click(); true" >/dev/null
expect "点「整理备份」：弹出窗口" "!!$local_sheet"
ev "($local_in_sheet)('本机异常').click(); true" >/dev/null
local_listed="[...$local_sheet.querySelectorAll('.tidy-row')].find((one) => one.textContent.includes('全链路笔记'))"
expect "本机异常里列着这一个，写着是 1 个文件" "!!($local_listed) && ($local_listed).textContent.includes('文件 1 个')"
ev "($local_in_sheet)('下一步').click(); true" >/dev/null
expect "下一步：到确认" "!!($local_in_sheet)('开始整理')"
ev "($local_in_sheet)('开始整理').click(); true" >/dev/null
for _ in {1..300}; do [[ -f $local_lost ]] && break; sleep 0.1; done
cmp -s "$local_lost" "$local_from/全链路笔记.md" || { print -r -- "✗ 开始整理以后原件没回来，或者和原来的不一样：$(ls -l "$local_lost" 2>&1)"; exit 1; }
print -r -- "✓ 从备份恢复：拖进来的那份原样回来了"
